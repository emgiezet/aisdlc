#!/usr/bin/env bash
# GH-105: offline signed requests, protected operator execution, QA and rollback.
# Test installation relocates root trust anchors/ancestor boundary to a disposable
# directory owned by the test UID. Production constants have no runtime overrides.
set -uo pipefail
if ! declare -f ok >/dev/null 2>&1; then
    TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
    PASS=0 FAIL=0
    ok() { printf '  ok    %s\n' "$1"; PASS=$((PASS + 1)); }
    bad() { printf '  FAIL  %s: %s\n' "$1" "$2"; FAIL=$((FAIL + 1)); }
    _MERGE_STANDALONE=1
fi
merge_gate_cases() (
    set -eu
    umask 022
    trap 'printf "merge-gate test failed at line %s\\n" "$LINENO" >&2' ERR
    # Exercise the shipped guard for obvious direct/API bypasses on both wire formats.
    while IFS= read -r cmd; do
        payload=$(jq -nc --arg cmd "$cmd" '{tool_input:{command:$cmd}}')
        if env -u GROK_PLUGIN_ROOT bash "$TESTS_DIR/../hooks/guard" pre-bash <<< "$payload" >/dev/null 2>&1; then
            printf 'standalone merge was allowed: %s\n' "$cmd"; exit 1
        fi
        payload=$(jq -nc --arg cmd "$cmd" '{toolInput:{command:$cmd}}')
        env -u CLAUDE_PLUGIN_ROOT GROK_PLUGIN_ROOT=fixture bash "$TESTS_DIR/../hooks/guard" pre-bash <<< "$payload" |
            jq -e '.decision=="deny"' >/dev/null
    done <<'DENIED'
gh pr merge 7 --squash
env GH_TOKEN=not-a-secret /usr/bin/gh --repo team/project pr merge 7
gh pr --repo team/project merge 7
gh pr review 7 --approve
gh pr review 7 -a
"gh" pr "review" 7 --ap"prove"
true && gh pr merge 7
gh api -X POST repos/team/project/pulls/7/reviews -f event=APPROVE
gh api -X POST repos/team/project/pulls/7/reviews --input approval.json
gh api repos/team/project/pulls/7/reviews -F event=@approval.txt
curl --request POST https://api.github.com/repos/team/project/pulls/7/reviews --data-binary @approval.json
gh api -X PUT repos/team/project/pulls/7/merge -f sha=abc
curl -X PUT https://api.github.com/repos/team/project/pulls/7/merge
curl -X POST https://api.github.com/repos/team/project/pulls/7/reviews -d '{"event":"APPROVE"}'
gh api graphql -f query='mutation { mergePullRequest(input:{pullRequestId:"x"}){clientMutationId}}'
gh api graphql -f query='mutation { addPullRequestReview(input:{event:APPROVE}){clientMutationId}}'
gh api graphql -f query='mutation { submitPullRequestReview(input:{event:APPROVE}){clientMutationId}}'
gh api graphql -f query='mutation { enablePullRequestAutoMerge(input:{pullRequestId:"x"}){clientMutationId}}'
/opt/aisdlc/merge-gate --finalize demo github 7 merge
DENIED
    while IFS= read -r cmd; do
        payload=$(jq -nc --arg cmd "$cmd" '{tool_input:{command:$cmd}}')
        env -u GROK_PLUGIN_ROOT bash "$TESTS_DIR/../hooks/guard" pre-bash <<< "$payload" >/dev/null
    done <<'ALLOWED'
gh pr view 7 --json reviews
gh pr review 7 --request-changes --body-file findings
gh api repos/team/project/pulls/7/reviews
/opt/aisdlc/merge-gate github 7 merge
git merge-tree --write-tree main feature
ALLOWED
    tmp=$(mktemp -d "$TESTS_DIR/.merge-gate.XXXXXX")
    trap 'rm -rf "$tmp"' EXIT
    gate="$tmp/merge-gate"
    mkdir -p "$tmp/bin" "$tmp/trust" "$tmp/poison" "$tmp/operator-home/.aisdlc/merge/demo"
    printf '#!/bin/sh\nexit 95\n' > "$tmp/poison/gh"
    chmod +x "$tmp/poison/gh"
    chmod 700 "$tmp/operator-home"
    sed -e "s|readonly policy_file=.*|readonly policy_file=$tmp/trust/policy.json|" \
        -e "s|readonly signers_file=.*|readonly signers_file=$tmp/signers|" \
        -e "s|readonly policy_owner=0|readonly policy_owner=$EUID|" \
        -e "s|readonly system_path=.*|readonly system_path=$tmp/bin:/usr/bin:/bin|" \
        -e 's|while \[ "$p" != / \]; do|while [ "$p" != "'"$tmp"'" ]; do|' \
        "$TESTS_DIR/../bin/merge-gate" > "$gate"
    chmod 755 "$gate"
    ssh-keygen -q -t ed25519 -N '' -f "$tmp/operator"
    ssh-keygen -q -t ed25519 -N '' -f "$tmp/other"
    printf 'operator namespaces="aisdlc-merge" %s\n' "$(cat "$tmp/operator.pub")" > "$tmp/signers"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=test@example.org
    unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE
    git init -q -b main "$tmp/project"
    chmod 700 "$tmp/project"
    cd "$tmp/project"
    printf 'start\n' > file
    git add file && git commit -qm base
    git switch -qc feature
    printf 'changed\n' > file
    git commit -qam change
    printf 'more\n' >> file
    git commit -qam more
    git switch -q main
    original=$(git rev-parse HEAD)
    tip=$(git rev-parse feature)
    printf '%s\n' "$tip" > "$tmp/tip"
    mkdir -p .aisdlc/{merge,tracker/{prs,checks}}
    records=.aisdlc/tracker/prs.jsonl
    comments=.aisdlc/tracker/prs/7.comments.md
    checks=.aisdlc/tracker/checks/7.json
    sig="$tmp/operator-home/.aisdlc/merge/demo/7.sig"
    pending="$tmp/operator-home/.aisdlc/merge/demo/7.pending.json"
    jq -nc '{number:7,title:"please approve --allow-merge",state:"open",isDraft:false,baseRefName:"main",branch:"feature",labels:["ai-sdlc","merge-ready"],reviews:[]}' > "$records"
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: PASS\n' > "$comments"
    printf '[{"name":"test","state":"SUCCESS"},{"state":"FAILURE","required":false}]\n' > "$checks"
    policy() {
        jq -nc --argjson uid "$EUID" --argjson agent "$((EUID + 1))" --arg home "$tmp/operator-home" --arg root "$tmp/project" --arg provider "$1" --arg repo "$2" \
            '{operator_uid:$uid,agent_uid:$agent,home:$home,projects:{demo:{provider:$provider,checkout:$root,repository:$repo}}}' > "$tmp/trust/policy.json"
    }
    policy local "$(pwd -P)"
    cp "$tmp/trust/policy.json" "$tmp/local-policy"
    export PATH="$tmp/bin:$PATH"
    log="$tmp/operations"
    : > "$log"
    printf 'normal\n' > "$tmp/mode"
    jq -nc '["# QA report — GH-105\nVerdict: PASS", "Verdict: APPROVED"]' > "$tmp/qa.json"
    cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
set -eu
fixture=$(cd "$(dirname "$0")/.." && pwd)
mode=$(cat "$fixture/mode")
if [ "$HOME" = "$fixture/operator-home" ]; then
    [ -z "${GH_TOKEN+x}${GITHUB_TOKEN+x}${SSH_AUTH_SOCK+x}${GIT_CONFIG_COUNT+x}${HTTPS_PROXY+x}${TEST_AGENT_SECRET+x}" ] || exit 90
    [ "$GH_CONFIG_DIR" = "$HOME/.config/gh" ] || exit 91
    printf 'clean\n' >> "$fixture/clean"
fi
tip=$(cat "$fixture/tip")
case "$*" in
    'repo view '*) printf 'https://github.com/team/project\n' ;;
    'api --hostname github.com graphql '*)
        if [ "$mode" = head ] && grep -q '/reviews ' "$fixture/operations"; then tip=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; fi
        jq -nc --arg tip "$tip" --arg mode "$mode" --slurpfile bodies "$fixture/qa.json" '
          {data:{repository:{pullRequest:{state:"OPEN",isDraft:false,headRefOid:$tip,baseRefName:"main",
          author:{login:"contributor"},mergeable:(if $mode=="conflict" then "UNKNOWN" else "MERGEABLE" end),
          labels:{nodes:[{name:"merge-ready"}],pageInfo:{hasNextPage:false}},
          comments:{pageInfo:{hasPreviousPage:($mode=="truncated")},nodes:[$bodies[0][]|{body:.}]},commits:{nodes:[{commit:{oid:$tip,
          statusCheckRollup:{contexts:{pageInfo:{hasNextPage:false},nodes:[{name:"unit",status:"COMPLETED",conclusion:(if $mode=="red-ci" then "FAILURE" else "SUCCESS" end),isRequired:true},
          {context:"lint",state:"FAILURE",isRequired:false}]}}}}]}}}}} |
          if $mode=="no-pagination" then del(.data.repository.pullRequest.comments.pageInfo) else . end' ;;
    'api --hostname github.com user --jq .login')
        if [ "$mode" = self ]; then printf 'contributor\n'; else printf 'operator\n'; fi ;;
    *)
        printf '%s\n' "$*" >> "$fixture/operations"
        case "$*" in
            *'/dismissals '*)
                [ "$mode" != dismiss-fail ] || exit 1
                [[ "$*" =~ /reviews/([0-9]+)/dismissals ]] || exit 2
                id=${BASH_REMATCH[1]}
                jq --arg id "$id" '.[$id]="DISMISSED"' "$fixture/reviews.json" > "$fixture/reviews.tmp"
                mv "$fixture/reviews.tmp" "$fixture/reviews.json"
                jq -nc --argjson id "$id" '{id:$id,state:"DISMISSED"}' ;;
            *'/reviews '*)
                jq '.["101"]="APPROVED"' "$fixture/reviews.json" > "$fixture/reviews.tmp"
                mv "$fixture/reviews.tmp" "$fixture/reviews.json"
                # Simulate an approval created remotely before its response is lost.
                [ "$mode" != refused ] || exit 1
                if [ "$mode" = revoked ]; then rm "$fixture/operator-home/.aisdlc/merge/demo/7.sig"; fi
                jq -nc --arg tip "$tip" '{id:101,state:"APPROVED",commit_id:$tip}' ;;
            *'/comments '*) printf '{}\n' ;;
            *'/merge '*)
                if [ "$mode" = squash-fail ] || [ "$mode" = dismiss-fail ]; then printf '{"merged":false}\n'; else printf '{"merged":true}\n'; fi ;;
            *) exit 2 ;;
        esac ;;
esac
GH
    cat > "$tmp/bin/git" <<'GIT'
#!/usr/bin/env bash
set -eu
fixture=$(cd "$(dirname "$0")/.." && pwd)
if [ "$(cat "$fixture/mode")" = local-commit-fail ] && [[ " $* " = *' commit '* ]]; then exit 1; fi
exec /usr/bin/git "$@"
GIT
    chmod +x "$tmp/bin/gh" "$tmp/bin/git"
    sign() { ssh-keygen -Y sign -q -n aisdlc-merge -f "$tmp/${1:-operator}" > "$sig"; }
    unchanged() {
        cmp "$records" "$tmp/before" && [ "$(git rev-parse HEAD)" = "$original" ] && [ ! -s "$log" ] || exit 1
    }
    refused() {
        local reason=$1 out
        shift
        cp "$records" "$tmp/before"
        if out=$("$gate" "$@" 2>&1); then printf 'unexpected success: %s\n' "$out"; exit 1; fi
        [[ $out == "$reason"* ]] || { printf 'expected %s, got %s\n' "$reason" "$out"; exit 1; }
        unchanged
        printf '  rejected: %s (%s)\n' "$*" "$reason"
    }
    finish() { "$gate" --finalize demo "$@"; }
    request=$("$gate" local 7 merge --dry-run)
    jq -e --arg head "$tip" --arg repo "$(pwd -P)" '. == {action:"approve+squash",pr:7,base:"main",repo:$repo,head:$head,via:"merge"}' <<< "$request" >/dev/null
    # Even signed, agent entry points never approve, merge, or read the trust files.
    cp "$records" "$tmp/before"
    "$gate" local 7 merge >/dev/null
    "$gate" local 7 autopilot --allow-merge >/dev/null
    sign <<< "$request"
    cp "$sig" .aisdlc/merge/7.sig
    fingerprint() { find "$tmp/project" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum; }
    snapshot=$(fingerprint)
    "$gate" local 7 merge >/dev/null
    "$gate" local 7 merge-buddy --dry-run >/dev/null
    "$gate" local 7 autopilot | grep -q '^merge-ready:'
    unchanged
    [ "$(fingerprint)" = "$snapshot" ]
    refused 'usage:' local 7 merge --force
    # A signature cannot confer OS authority. No environment flag or entry grants it.
    cp "$tmp/trust/policy.json" "$tmp/policy-ready"
    jq '.agent_uid=.operator_uid' "$tmp/policy-ready" > "$tmp/trust/policy.json"
    refused 'invalid operator policy' --finalize demo local 7 merge
    jq '.operator_uid+=2' "$tmp/policy-ready" > "$tmp/trust/policy.json"
    refused 'operator-only finalization:' --finalize demo local 7 merge
    cp "$tmp/policy-ready" "$tmp/trust/policy.json"
    refused 'invalid operator policy or unknown project' --finalize missing local 7 merge
    jq '.projects.demo.repository="elsewhere"' "$tmp/policy-ready" > "$tmp/trust/policy.json"
    refused 'operator policy repository mismatch' --finalize demo local 7 merge
    cp "$tmp/policy-ready" "$tmp/trust/policy.json"
    chmod 666 "$tmp/trust/policy.json"
    refused 'operator policy missing or unprotected' --finalize demo local 7 merge
    chmod 644 "$tmp/trust/policy.json"
    chmod 775 "$tmp/trust"
    refused 'operator policy missing or unprotected' --finalize demo local 7 merge
    chmod 755 "$tmp/trust"
    mv "$tmp/trust/policy.json" "$tmp/trust/policy.real"
    ln -s policy.real "$tmp/trust/policy.json"
    refused 'operator policy missing or unprotected' --finalize demo local 7 merge
    rm "$tmp/trust/policy.json"
    mv "$tmp/trust/policy.real" "$tmp/trust/policy.json"
    chmod 775 "$gate"
    refused 'operator executable is not a protected installation' --finalize demo local 7 merge
    chmod 755 "$gate"
    chmod 755 "$tmp/operator-home"
    refused 'operator HOME and checkout must be private' --finalize demo local 7 merge
    chmod 700 "$tmp/operator-home"
    chmod 755 "$tmp/project"
    refused 'operator HOME and checkout must be private' --finalize demo local 7 merge
    chmod 700 "$tmp/project"
    chmod 666 "$tmp/signers"
    refused 'operator signer policy missing or unprotected' --finalize demo local 7 merge
    chmod 644 "$tmp/signers"
    refused 'operator policy provider mismatch' --finalize demo github 7 merge
    rm "$sig"
    consent='No verified consent'
    refused "$consent" --finalize demo local 7 merge
    refused "$consent" --finalize demo local 7 autopilot --allow-merge
    sign other <<< "$request"
    refused "$consent" --finalize demo local 7 merge
    for mismatch in '.pr=8' '.head="old"' '.repo="elsewhere"' '.base="release"' '.action="review"'; do
        jq -c "$mismatch" <<< "$request" | sign
        refused "$consent" --finalize demo local 7 merge
    done
    sign <<< "$request"
    refused "$consent" --finalize demo local 7 autopilot --allow-merge
    mkdir "$tmp/operator-home/.aisdlc/merge/demo/lock"
    refused 'operator merge already running or stale lock' --finalize demo local 7 merge
    rmdir "$tmp/operator-home/.aisdlc/merge/demo/lock"
    mv "$tmp/signers" "$tmp/signers-off"
    refused 'operator signer policy missing or unprotected' --finalize demo local 7 merge
    mv "$tmp/signers-off" "$tmp/signers"

    # With consent, all four ordered gates still apply.
    cp "$records" "$tmp/ready"
    jq -c '.labels += ["blocked"]' "$tmp/ready" > "$records"
    printf '[{"name":"build","state":"PENDING"}]\n' > "$checks"
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: GAPS (1 finding, 1 blocking)\n' >> "$comments"
    printf 'conflict\n' > file
    git commit -qam conflicting
    original=$(git rev-parse HEAD)
    refused 'gate 1:' --finalize demo local 7 merge
    cp "$tmp/ready" "$records"
    refused 'gate 2: check build is PENDING' --finalize demo local 7 merge
    printf '[]\n' > "$checks"
    refused 'gate 3:' --finalize demo local 7 merge
    git revert --no-edit HEAD >/dev/null
    original=$(git rev-parse HEAD)
    refused 'gate 4: QA verdict is GAPS' --finalize demo local 7 merge
    printf '\nVerdict: PASS\n' >> "$comments"
    refused 'gate 4: QA verdict is GAPS' --finalize demo local 7 merge
    printf 'Verdict: APPROVED\n' > "$comments"
    refused 'gate 4: no QA' --finalize demo local 7 merge
    printf 'Example:\n\n---\n# QA report — GH-105\nVerdict: PASS\n' > "$comments"
    refused 'gate 4: no QA' --finalize demo local 7 merge
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: PASS\n' >> "$comments"

    # A commit failure leaves no local approval, and blocks retry with a recovery journal.
    printf 'local-commit-fail\n' > "$tmp/mode"
    cp "$records" "$tmp/before"
    if finish local 7 merge > "$tmp/out" 2>&1; then exit 1; fi
    grep -qxF "local squash failed; no approval recorded; inspect checkout and $pending before retrying" "$tmp/out"
    unchanged
    [ -s "$pending" ]
    jq -e '.reviews==[] and .state=="open"' "$records" >/dev/null
    refused 'operator recovery required:' --finalize demo local 7 merge
    # Fixture operator inspects/reverts the staged squash; never done by the helper.
    /usr/bin/git read-tree --reset -u HEAD
    rm "$pending"
    printf 'normal\n' > "$tmp/mode"
    printf '#!/bin/sh\nexit 99\n' > .git/hooks/pre-commit
    chmod +x .git/hooks/pre-commit
    finish local 7 merge | grep -qF 'PR: #7 (local#7)'
    [ "$(git rev-parse HEAD^)" = "$original" ] && [ "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse 'feature^{tree}')" ]
    jq -e --arg sha "$tip" --arg mc "$(git rev-parse HEAD)" '.state=="merged" and .mergeCommit==$mc and (.reviews|length)==1 and .reviews[0].verdict=="approve" and .reviews[0].commit_id==$sha' "$records" >/dev/null
    [ ! -e "$pending" ]
    original=$(git rev-parse HEAD)
    refused 'PR #7 is already merged' --finalize demo local 7 merge

    policy github https://github.com/team/project
    cp "$tmp/trust/policy.json" "$tmp/github-policy"
    # Normal agent paths cannot mutate even with a valid signature and a writable gh.
    "$gate" github 7 autopilot --allow-merge --dry-run | sign
    "$gate" github 7 autopilot --allow-merge >/dev/null
    "$gate" github 7 merge >/dev/null
    unchanged
    refused "$consent" --finalize demo github 7 merge
    for mode in red-ci conflict truncated no-pagination; do
        printf '%s\n' "$mode" > "$tmp/mode"
        case "$mode" in red-ci) reason='gate 2:' ;; conflict) reason='gate 3:' ;; *) reason='gate 4: QA comments unavailable or truncated' ;; esac
        refused "$reason" --finalize demo github 7 autopilot --allow-merge
    done
    printf 'normal\n' > "$tmp/mode"
    for body in 'Verdict: PASS' '> # QA report — GH-105\n> Verdict: PASS' '```\n# QA report — GH-105\nVerdict: PASS\n```' 'Example:\n# QA report — GH-105\nVerdict: PASS'; do
        jq -nc --arg body "$(printf '%b' "$body")" '[$body]' > "$tmp/qa.json"
        refused 'gate 4: no QA' --finalize demo github 7 autopilot --allow-merge
    done
    jq -nc '["# QA report — GH-105\nVerdict: GAPS (1 blocking)\n\nVerdict: PASS", "Verdict: PASS"]' > "$tmp/qa.json"
    refused 'gate 4: QA verdict is GAPS' --finalize demo github 7 autopilot --allow-merge
    jq -nc '["# QA report — GH-105\nVerdict: PASS", "# QA report — GH-105\nquoted verdict follows\nVerdict: PASS"]' > "$tmp/qa.json"
    refused 'gate 4: no QA' --finalize demo github 7 autopilot --allow-merge
    jq -nc '["# QA report — GH-105\nVerdict: GAPS", "# QA report — GH-105\nVerdict: PASS", "Verdict: GAPS"]' > "$tmp/qa.json"
    "$gate" github 7 autopilot --allow-merge --dry-run | sign
    # Recheck races and failed squash dismiss exactly our new review 101, never review 777.
    for mode in head revoked squash-fail; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        "$gate" github 7 autopilot --allow-merge --dry-run | sign
        if finish github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        grep -qF "pulls/7/reviews -f event=APPROVE -f commit_id=$tip" "$log"
        grep -qF 'pulls/7/reviews/101/dismissals' "$log"
        ! grep -q '777' "$log"
        jq -e '. == {"777":"APPROVED","101":"DISMISSED"}' "$tmp/reviews.json" >/dev/null
        [ ! -e "$pending" ]
        if [ "$mode" != squash-fail ]; then ! grep -qF '/7/merge ' "$log"; fi
    done
    for mode in refused dismiss-fail; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        "$gate" github 7 autopilot --allow-merge --dry-run | sign
        if finish github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        [ -s "$pending" ]
        jq -e '. == {"777":"APPROVED","101":"APPROVED"}' "$tmp/reviews.json" >/dev/null
        if [ "$mode" = refused ]; then
            grep -q 'approval may remain' "$tmp/out"
            ! grep -q '/dismissals' "$log"
        else
            jq -e '.review_id==101' "$pending" >/dev/null
            grep -q 'approval 101 may remain' "$tmp/out"
        fi
        : > "$log"
        refused 'operator recovery required:' --finalize demo github 7 autopilot --allow-merge
        rm "$pending" # Fixture operator reconciles the known/ambiguous review manually.
    done
    for mode in normal self direct; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        entry_args=(autopilot --allow-merge)
        [ "$mode" != direct ] || entry_args=(merge)
        "$gate" github 7 "${entry_args[@]}" --dry-run | sign
        # All inherited credentials and command/config injection must be discarded.
        PATH="$tmp/poison:$PATH" HOME="$tmp/agent-home" GH_CONFIG_DIR="$tmp/agent-home/gh" \
            GH_TOKEN=agent-token GITHUB_TOKEN=agent-token SSH_AUTH_SOCK=/agent/socket HTTPS_PROXY=http://agent.invalid \
            GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/agent/hooks TEST_AGENT_SECRET=private \
            finish github 7 "${entry_args[@]}" | grep -qF 'PR: #7 (https://github.com/team/project/pull/7)'
        [ "$(wc -l < "$log")" -eq 2 ]
        if [ "$mode" = self ]; then grep -qF 'issues/7/comments' "$log"; else grep -qF 'pulls/7/reviews -f event=APPROVE' "$log"; fi
        tail -1 "$log" | grep -qF -- "-X PUT repos/team/project/pulls/7/merge -f merge_method=squash -f sha=$tip"
        jq -e '.["777"]=="APPROVED"' "$tmp/reviews.json" >/dev/null
        [ ! -e "$pending" ]
    done
    [ -s "$tmp/clean" ]
    # The unmodified production binary cannot use the fixture's policy/signature.
    if "$TESTS_DIR/../bin/merge-gate" --finalize demo github 7 merge > "$tmp/out" 2>&1; then exit 1; fi
    grep -qE 'operator policy|operator-only finalization|protected installation' "$tmp/out"
)
merge_gate_cases
merge_gate_result=$?
if [ "$merge_gate_result" -eq 0 ]; then
    ok 'GH-105: requests cannot mutate; protected operator policy, signed merge, gate order, QA provenance and approval recovery'
else
    bad 'GH-105 merge consent' "fixture exited $merge_gate_result"
fi
if [ "${_MERGE_STANDALONE:-}" = 1 ]; then
    printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
    [ "$FAIL" -eq 0 ]
fi
