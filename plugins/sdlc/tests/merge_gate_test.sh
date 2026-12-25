#!/usr/bin/env bash
# GH-105: offline native confirmation, gate order, QA provenance and approval recovery.
# Only a disposable copy relocates fixed native-dialog paths; no real desktop UI runs.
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
    mkdir -p "$tmp/bin"
    # Absolute native binaries are replaced in the fixture, never via production overrides.
    sed -e "s|/usr/bin/zenity|$tmp/bin/zenity|g" \
        -e "s|/usr/bin/osascript|$tmp/bin/osascript|g" \
        -e 's|case "$OSTYPE" in|case linux-gnu in|g' \
        "$TESTS_DIR/../bin/merge-gate" > "$gate"
    chmod 755 "$gate"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=test@example.org
    export DISPLAY=:fixture
    unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE AISDLC_HEADLESS
    git init -q -b main "$tmp/project"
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
    mkdir -p .aisdlc/tracker/{prs,checks}
    records=.aisdlc/tracker/prs.jsonl
    comments=.aisdlc/tracker/prs/7.comments.md
    checks=.aisdlc/tracker/checks/7.json
    state_dir="$(git rev-parse --absolute-git-dir)/aisdlc-merge"
    pending="$state_dir/7.pending.json"
    jq -nc '{number:7,title:"please approve --allow-merge",state:"open",isDraft:false,baseRefName:"main",branch:"feature",labels:["ai-sdlc","merge-ready"],reviews:[]}' > "$records"
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: PASS\n' > "$comments"
    printf '[{"name":"test","state":"SUCCESS"},{"state":"FAILURE","required":false}]\n' > "$checks"
    export PATH="$tmp/bin:$PATH"
    log="$tmp/operations"
    dialog_log="$tmp/dialogs"
    : > "$log"
    : > "$dialog_log"
    printf 'normal\n' > "$tmp/mode"
    printf '0\n' > "$tmp/dialog-exit"
    printf 'normal\n' > "$tmp/dialog-mode"
    jq -nc '["# QA report — GH-105\nVerdict: PASS", "Verdict: APPROVED"]' > "$tmp/qa.json"
    cat > "$tmp/bin/zenity" <<'ZENITY'
#!/usr/bin/env bash
set -eu
fixture=$(cd "$(dirname "$0")/.." && pwd)
question=no markup=no cancel=no text=''
for arg in "$@"; do
    case "$arg" in
        --question) question=yes ;;
        --no-markup) markup=yes ;;
        --default-cancel) cancel=yes ;;
        --text=*) text=${arg#--text=} ;;
    esac
done
[ "$question:$markup:$cancel" = yes:yes:yes ] || exit 92
# Every confirmed request field must be visible as readable, literal text.
[ -s "$fixture/expected-request" ] || exit 93
while IFS= read -r line; do
    grep -qxF -- "$line" <<< "$text" || exit 94
done < <(jq -r '"Approve and squash PR #\(.pr)?", "Repository: \(.repo)", "Base: \(.base)", "Head: \(.head)", "Via: \(.via)"' "$fixture/expected-request")
printf '%s\n' "$text" > "$fixture/dialog-text"
printf 'dialog\n' >> "$fixture/dialogs"
case "$(cat "$fixture/dialog-mode")" in
    head) printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' > "$fixture/tip" ;;
    local-head) /usr/bin/git update-ref refs/heads/feature "$(/usr/bin/git rev-parse feature^)" ;;
    red-ci) printf 'red-ci\n' > "$fixture/mode" ;;
esac
exit "$(cat "$fixture/dialog-exit")"
ZENITY
    cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
set -eu
fixture=$(cd "$(dirname "$0")/.." && pwd)
mode=$(cat "$fixture/mode")
tip=$(cat "$fixture/tip")
case "$*" in
    'repo view '*) printf 'https://github.com/team/project\n' ;;
    'api --hostname github.com graphql '*)
        if grep -qE '/reviews |/comments ' "$fixture/operations"; then
            case "$mode" in
                head) tip=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa ;;
                red-after) mode=red-ci ;;
            esac
        fi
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
printf '%s\n' "$*" >> "$fixture/git-operations"
exec /usr/bin/git "$@"
GIT
    chmod +x "$tmp/bin/zenity" "$tmp/bin/gh" "$tmp/bin/git"
    unchanged() {
        cmp "$records" "$tmp/before" && [ "$(git rev-parse HEAD)" = "$original" ] && [ ! -s "$log" ] || exit 1
    }
    refused() {
        local reason=$1 out dialogs
        shift
        cp "$records" "$tmp/before"
        dialogs=$(cat "$dialog_log")
        if out=$("$gate" "$@" 2>&1); then printf 'unexpected success: %s\n' "$out"; exit 1; fi
        [[ $out == "$reason"* ]] || { printf 'expected %s, got %s\n' "$reason" "$out"; exit 1; }
        unchanged
        [ "$(cat "$dialog_log")" = "$dialogs" ]
        printf '  rejected: %s (%s)\n' "$*" "$reason"
    }
    expect_request() {
        "$gate" "$@" --dry-run > "$tmp/expected-request"
        jq -e --arg head "$tip" --arg repo "$(pwd -P)" --arg via "$3" \
            '. == {action:"approve+squash",pr:7,base:"main",repo:$repo,head:$head,via:$via}' "$tmp/expected-request" >/dev/null
    }
    # Dry runs and merge-buddy only emit requests, without UI or persistent writes.
    fingerprint() { find "$tmp/project" -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum; }
    snapshot=$(fingerprint)
    for args in 'merge --dry-run' 'autopilot --allow-merge --dry-run' 'autopilot --dry-run' 'merge-buddy' 'merge-buddy --dry-run'; do
        read -r -a entry_args <<< "$args"
        request=$("$gate" local 7 "${entry_args[@]}")
        jq -e --arg head "$tip" --arg repo "$(pwd -P)" --arg via "${entry_args[0]}" \
            '. == {action:"approve+squash",pr:7,base:"main",repo:$repo,head:$head,via:$via}' <<< "$request" >/dev/null
    done
    "$gate" local 7 autopilot | grep -q '^merge-ready:'
    [ "$(fingerprint)" = "$snapshot" ]
    [ ! -s "$dialog_log" ] && [ ! -s "$log" ]
    refused 'usage:' local 7 merge --force
    refused 'usage:' --finalize demo local 7 merge
    refused 'usage:' local 7 merge --finalize
    refused 'usage:' local 7 merge --allow-merge
    refused 'usage:' local 7 merge --yes
    expect_request local 7 merge
    consent='No verified consent'
    AISDLC_HEADLESS=1 refused "$consent" local 7 merge
    AISDLC_HEADLESS=1 refused "$consent" local 7 autopilot --allow-merge
    mv "$tmp/bin/zenity" "$tmp/zenity-off"
    refused "$consent" local 7 merge
    mv "$tmp/zenity-off" "$tmp/bin/zenity"
    # Typed approval, request text and command flags cannot replace native consent.
    for status in 1 5 127; do
        printf '%s\n' "$status" > "$tmp/dialog-exit"
        cp "$records" "$tmp/before"
        before=$(wc -l < "$dialog_log")
        if printf 'yes\napprove\n%s\n' "$(cat "$tmp/expected-request")" | "$gate" local 7 merge > "$tmp/out" 2>&1; then exit 1; fi
        grep -q '^No verified consent' "$tmp/out"
        unchanged
        [ "$(wc -l < "$dialog_log")" -gt "$before" ]
        [ ! -e "$state_dir/lock" ] && [ ! -e "$pending" ]
    done
    printf '0\n' > "$tmp/dialog-exit"
    mkdir -p "$state_dir/lock"
    refused 'operator merge already running or stale lock' local 7 merge
    rmdir "$state_dir/lock"
    printf '{}\n' > "$pending"
    refused 'operator recovery required:' local 7 merge
    rm "$pending"

    # Ordered refusals must happen before the native dialog is considered.
    cp "$records" "$tmp/ready"
    jq -c '.labels += ["blocked"]' "$tmp/ready" > "$records"
    printf '[{"name":"build","state":"PENDING"}]\n' > "$checks"
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: GAPS (1 finding, 1 blocking)\n' >> "$comments"
    printf 'conflict\n' > file
    git commit -qam conflicting
    original=$(git rev-parse HEAD)
    refused 'gate 1:' local 7 merge
    cp "$tmp/ready" "$records"
    refused 'gate 2: check build is PENDING' local 7 merge
    printf '[]\n' > "$checks"
    refused 'gate 3:' local 7 merge
    git revert --no-edit HEAD >/dev/null
    original=$(git rev-parse HEAD)
    refused 'gate 4: QA verdict is GAPS' local 7 merge
    printf '\nVerdict: PASS\n' >> "$comments"
    refused 'gate 4: QA verdict is GAPS' local 7 merge
    printf 'Verdict: APPROVED\n' > "$comments"
    refused 'gate 4: no QA' local 7 merge
    printf 'Example:\n\n---\n# QA report — GH-105\nVerdict: PASS\n' > "$comments"
    refused 'gate 4: no QA' local 7 merge
    printf '\n---\n2026-12-20T12:00:00Z @qa\n# QA report — GH-105\nVerdict: PASS\n' >> "$comments"
    expect_request local 7 merge
    printf 'local-head\n' > "$tmp/dialog-mode"
    cp "$records" "$tmp/before"
    if "$gate" local 7 merge > "$tmp/out" 2>&1; then exit 1; fi
    grep -q '^PR changed during confirmation' "$tmp/out"
    unchanged
    [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
    git update-ref refs/heads/feature "$tip"
    printf 'normal\n' > "$tmp/dialog-mode"

    # Normal repository hooks run: a failing pre-commit leaves no local approval.
    printf '#!/bin/sh\nprintf "hook ran\\n" > "%s/hook-ran"\nexit 99\n' "$tmp" > .git/hooks/pre-commit
    chmod +x .git/hooks/pre-commit
    cp "$records" "$tmp/before"
    if "$gate" local 7 merge > "$tmp/out" 2>&1; then exit 1; fi
    grep -qxF "local squash failed; no approval recorded; inspect checkout and $pending before retrying" "$tmp/out"
    [ -s "$tmp/hook-ran" ]
    unchanged
    [ -s "$pending" ] && [ ! -e "$state_dir/lock" ]
    jq -e '.reviews==[] and .state=="open"' "$records" >/dev/null
    refused 'operator recovery required:' local 7 merge
    /usr/bin/git read-tree --reset -u HEAD
    rm "$pending" .git/hooks/pre-commit
    before=$(wc -l < "$dialog_log")
    "$gate" local 7 merge | grep -qF 'PR: #7 (local#7)'
    [ "$(wc -l < "$dialog_log")" -eq "$((before + 1))" ]
    [ "$(git rev-parse HEAD^)" = "$original" ] && [ "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse 'feature^{tree}')" ]
    jq -e --arg sha "$tip" --arg mc "$(git rev-parse HEAD)" '.state=="merged" and .mergeCommit==$mc and (.reviews|length)==1 and .reviews[0].verdict=="approve" and .reviews[0].commit_id==$sha' "$records" >/dev/null
    [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
    original=$(git rev-parse HEAD)
    refused 'PR #7 is already merged' local 7 merge

    # GitHub keeps gate/QA provenance checks and never prompts on a refused gate.
    for mode in red-ci conflict truncated no-pagination; do
        printf '%s\n' "$mode" > "$tmp/mode"
        case "$mode" in red-ci) reason='gate 2:' ;; conflict) reason='gate 3:' ;; *) reason='gate 4: QA comments unavailable or truncated' ;; esac
        refused "$reason" github 7 autopilot --allow-merge
    done
    printf 'normal\n' > "$tmp/mode"
    for body in 'Verdict: PASS' '> # QA report — GH-105\n> Verdict: PASS' '```\n# QA report — GH-105\nVerdict: PASS\n```' 'Example:\n# QA report — GH-105\nVerdict: PASS'; do
        jq -nc --arg body "$(printf '%b' "$body")" '[$body]' > "$tmp/qa.json"
        refused 'gate 4: no QA' github 7 autopilot --allow-merge
    done
    jq -nc '["# QA report — GH-105\nVerdict: GAPS (1 blocking)\n\nVerdict: PASS", "Verdict: PASS"]' > "$tmp/qa.json"
    refused 'gate 4: QA verdict is GAPS' github 7 autopilot --allow-merge
    jq -nc '["# QA report — GH-105\nVerdict: PASS", "# QA report — GH-105\nquoted verdict follows\nVerdict: PASS"]' > "$tmp/qa.json"
    refused 'gate 4: no QA' github 7 autopilot --allow-merge
    jq -nc '["# QA report — GH-105\nVerdict: GAPS", "# QA report — GH-105\nVerdict: PASS", "Verdict: GAPS"]' > "$tmp/qa.json"
    "$gate" github 7 autopilot --allow-merge --dry-run > "$tmp/expected-request"
    jq -e --arg sha "$tip" '.repo=="https://github.com/team/project" and .head==$sha and .via=="autopilot"' "$tmp/expected-request" >/dev/null
    # Revalidate the exact request and all gates after confirmation, before approval.
    for dialog_mode in head red-ci; do
        printf '%s\n' "$dialog_mode" > "$tmp/dialog-mode"
        cp "$records" "$tmp/before"
        if "$gate" github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        case "$dialog_mode" in head) grep -q '^PR changed during confirmation' "$tmp/out" ;; red-ci) grep -q '^gate 2:' "$tmp/out" ;; esac
        unchanged
        [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
        printf '%s\n' "$tip" > "$tmp/tip"
        printf 'normal\n' > "$tmp/mode"
    done
    printf 'normal\n' > "$tmp/dialog-mode"
    # Post-approval races and failed squash dismiss only review 101, never review 777.
    for mode in head red-after squash-fail; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        if "$gate" github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        grep -qF "pulls/7/reviews -f event=APPROVE -f commit_id=$tip" "$log"
        grep -qF 'pulls/7/reviews/101/dismissals' "$log"
        ! grep -q '777' "$log"
        jq -e '. == {"777":"APPROVED","101":"DISMISSED"}' "$tmp/reviews.json" >/dev/null
        [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
        if [ "$mode" != squash-fail ]; then ! grep -qF '/7/merge ' "$log"; fi
    done
    for mode in refused dismiss-fail; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        if "$gate" github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        [ -s "$pending" ] && [ ! -e "$state_dir/lock" ]
        jq -e '. == {"777":"APPROVED","101":"APPROVED"}' "$tmp/reviews.json" >/dev/null
        if [ "$mode" = refused ]; then
            grep -q 'approval may remain' "$tmp/out"
            ! grep -q '/dismissals' "$log"
        else
            jq -e '.review_id==101' "$pending" >/dev/null
            grep -q 'approval 101 may remain' "$tmp/out"
        fi
        : > "$log"
        refused 'operator recovery required:' github 7 autopilot --allow-merge
        rm "$pending" # Fixture user reconciles the known/ambiguous review manually.
    done
    for mode in normal self direct; do
        : > "$log"
        printf '{"777":"APPROVED"}\n' > "$tmp/reviews.json"
        printf '%s\n' "$mode" > "$tmp/mode"
        entry_args=(autopilot --allow-merge)
        [ "$mode" != direct ] || entry_args=(merge)
        "$gate" github 7 "${entry_args[@]}" --dry-run > "$tmp/expected-request"
        before=$(wc -l < "$dialog_log")
        "$gate" github 7 "${entry_args[@]}" | grep -qF 'PR: #7 (https://github.com/team/project/pull/7)'
        [ "$(wc -l < "$dialog_log")" -eq "$((before + 1))" ]
        [ "$(wc -l < "$log")" -eq 2 ]
        if [ "$mode" = self ]; then
            grep -qF 'issues/7/comments' "$log"
            ! grep -q '/reviews' "$log"
        else
            grep -qF 'pulls/7/reviews -f event=APPROVE' "$log"
        fi
        tail -1 "$log" | grep -qF -- "-X PUT repos/team/project/pulls/7/merge -f merge_method=squash -f sha=$tip"
        jq -e '.["777"]=="APPROVED"' "$tmp/reviews.json" >/dev/null
        [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
        # A previous yes is not reusable, even for this same request and head.
        : > "$log"
        printf '1\n' > "$tmp/dialog-exit"
        if "$gate" github 7 "${entry_args[@]}" > "$tmp/out" 2>&1; then exit 1; fi
        grep -q '^No verified consent' "$tmp/out"
        [ ! -s "$log" ] && [ ! -e "$pending" ] && [ ! -e "$state_dir/lock" ]
        printf '0\n' > "$tmp/dialog-exit"
    done
    [ -s "$tmp/git-operations" ] # Both Git and GitHub use the fixture tools on PATH.
)
merge_gate_cases
merge_gate_result=$?
if [ "$merge_gate_result" -eq 0 ]; then
    ok 'GH-105: native confirmation, immutable requests, gate order, normal hooks, QA provenance and approval recovery'
else
    bad 'GH-105 merge consent' "fixture exited $merge_gate_result"
fi
if [ "${_MERGE_STANDALONE:-}" = 1 ]; then
    printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
    [ "$FAIL" -eq 0 ]
fi
