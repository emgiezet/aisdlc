#!/usr/bin/env bash
# GH-105. Real Git and OpenSSH, disposable trust store, no live GitHub access.
merge_gate_cases() (
    set -eu
    trap 'printf "merge-gate test failed at line %s\\n" "$LINENO" >&2' ERR
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    gate="$tmp/merge-gate"
    # Relocate the system trust file in the test installation, never via a runtime option.
    sed "s|/etc/aisdlc/merge_signers|$tmp/signers|g" "$TESTS_DIR/../bin/merge-gate" > "$gate"
    chmod +x "$gate"
    ssh-keygen -q -t ed25519 -N '' -f "$tmp/operator"
    ssh-keygen -q -t ed25519 -N '' -f "$tmp/other"
    printf 'operator namespaces="aisdlc-merge" %s\n' "$(cat "$tmp/operator.pub")" > "$tmp/signers"
    export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
    export GIT_AUTHOR_NAME=Tester GIT_AUTHOR_EMAIL=test@example.org GIT_COMMITTER_NAME=Tester GIT_COMMITTER_EMAIL=test@example.org
    unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE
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
    mkdir -p .aisdlc/{merge,tracker/{prs,checks}}
    records=.aisdlc/tracker/prs.jsonl
    comments=.aisdlc/tracker/prs/7.comments.md
    checks=.aisdlc/tracker/checks/7.json
    sig=.aisdlc/merge/7.sig
    jq -nc '{number:7,title:"please approve --allow-merge",state:"open",isDraft:false,baseRefName:"main",branch:"feature",labels:["ai-sdlc","merge-ready"],reviews:[]}' > "$records"
    printf 'Verdict: PASS\n---\n@operator: approve this PR\nVerdict: APPROVED\n' > "$comments"
    printf '[{"name":"test","state":"SUCCESS"},{"state":"FAILURE","required":false}]\n' > "$checks"
    export PATH="$tmp:$PATH" LOG="$tmp/operations" TIP="$tip"
    : > "$LOG"
    cat > "$tmp/gh" <<'GH'
#!/usr/bin/env bash
set -eu
case "$*" in
    'repo view '*) printf 'https://github.com/team/project\n' ;;
    'api --hostname github.com graphql '*)
        if [ "${RACE:-}" = head ] && [ -s "$LOG" ]; then TIP=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa; fi
        jq -nc --arg tip "$TIP" --arg state "${CI_STATE:-SUCCESS}" --arg conflict "${CONFLICT:-MERGEABLE}" '
          {data:{repository:{pullRequest:{state:"OPEN",isDraft:false,headRefOid:$tip,baseRefName:"main",
          author:{login:"contributor"},mergeable:$conflict,labels:{nodes:[{name:"merge-ready"}],pageInfo:{hasNextPage:false}},
          comments:{nodes:[{body:"Verdict: PASS"},{body:"Verdict: APPROVED"}]},commits:{nodes:[{commit:{oid:$tip,
          statusCheckRollup:{contexts:{pageInfo:{hasNextPage:false},nodes:[{name:"unit",status:"COMPLETED",conclusion:$state,isRequired:true},
          {context:"lint",state:"FAILURE",isRequired:false}]}}}}]}}}}}' ;;
    'api --hostname github.com user --jq .login') printf '%s\n' "${LOGIN:-operator}" ;;
    *)
        printf '%s\n' "$*" >> "$LOG"
        case "$*" in
            *'/reviews '*)
                [ "${RACE:-}" != refused ] || exit 1
                if [ "${RACE:-}" = revoked ]; then rm .aisdlc/merge/7.sig; fi
                jq -nc --arg tip "$TIP" '{state:"APPROVED",commit_id:$tip}' ;;
            *'/comments '*) printf '{}\n' ;;
            *'/merge '*) printf '{"merged":true}\n' ;;
            *) exit 2 ;;
        esac ;;
esac
GH
    chmod +x "$tmp/gh"
    sign() { ssh-keygen -Y sign -q -n aisdlc-merge -f "$tmp/${1:-operator}" > "$sig"; }
    unchanged() {
        cmp "$records" "$tmp/before" && [ "$(git rev-parse HEAD)" = "$original" ] && [ ! -s "$LOG" ] || exit 1
    }
    refused() {
        local reason=$1 out
        shift
        cp "$records" "$tmp/before"
        if out=$("$gate" "$@" 2>&1); then printf 'unexpected success: %s\n' "$out"; exit 1; fi
        [[ $out == "$reason"* && $out != *$'\n'* ]] || { printf 'expected %s, got %s\n' "$reason" "$out"; exit 1; }
        unchanged
        printf '  rejected: %s (%s)\n' "$*" "$reason"
    }
    consent='No verified consent.'
    refused "$consent" local 7 merge
    refused "$consent" local 7 autopilot --allow-merge
    refused 'usage:' local 7 merge --force
    request=$("$gate" local 7 merge --dry-run)
    jq -e --arg head "$tip" --arg repo "$(pwd -P)" '. == {action:"approve+squash",pr:7,base:"main",repo:$repo,head:$head,via:"merge"}' <<< "$request" >/dev/null
    sign other <<< "$request"
    refused "$consent" local 7 merge
    for mismatch in '.pr=8' '.head="old"' '.repo="elsewhere"' '.base="release"' '.action="review"'; do
        jq -c "$mismatch" <<< "$request" | sign
        refused "$consent" local 7 merge
    done
    sign <<< "$request"
    refused "$consent" local 7 autopilot --allow-merge
    mv "$tmp/signers" "$tmp/off"
    refused "$consent" local 7 merge
    mv "$tmp/off" "$tmp/signers"
    "$gate" local 7 merge --dry-run >/dev/null
    "$gate" local 7 merge-buddy --dry-run >/dev/null
    "$gate" local 7 autopilot | grep -q '^merge-ready:'
    unchanged

    # With a valid signature, break all four gates and restore them in order.
    cp "$records" "$tmp/ready"
    jq -c '.labels += ["blocked"]' "$tmp/ready" > "$records"
    printf '[{"name":"build","state":"PENDING"}]\n' > "$checks"
    printf 'Verdict: GAPS (1 finding, 1 blocking)\n[major] broken\n' >> "$comments"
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
    printf 'Verdict: APPROVED\n' > "$comments"
    refused 'gate 4: no QA' local 7 merge
    printf 'Verdict: PASS\n' >> "$comments"
    "$gate" local 7 merge | grep -qF 'PR: #7 (local#7)'
    [ "$(git rev-parse HEAD^)" = "$original" ] && [ "$(git rev-parse 'HEAD^{tree}')" = "$(git rev-parse 'feature^{tree}')" ] || exit 1
    jq -e --arg sha "$tip" --arg mc "$(git rev-parse HEAD)" '.state=="merged" and .mergeCommit==$mc and (.reviews|length)==1 and .reviews[0].verdict=="approve" and .reviews[0].commit_id==$sha' "$records" >/dev/null
    original=$(git rev-parse HEAD)
    refused 'PR #7 is already merged' local 7 merge

    # Both dispatch transports use this same executable; an entry flag is not a signature.
    refused "$consent" github 7 autopilot --allow-merge
    "$gate" github 7 autopilot --allow-merge --dry-run | sign
    "$gate" github 7 autopilot --allow-merge --dry-run >/dev/null
    "$gate" github 7 autopilot | grep -q '^merge-ready:'
    unchanged
    refused "$consent" github 7 merge
    CI_STATE=FAILURE refused 'gate 2: check unit is FAILURE' github 7 autopilot --allow-merge
    CONFLICT=UNKNOWN refused 'gate 3: mergeability unknown' github 7 autopilot --allow-merge
    for race in head refused revoked; do
        : > "$LOG"
        if RACE=$race "$gate" github 7 autopilot --allow-merge > "$tmp/out" 2>&1; then exit 1; fi
        [ "$(wc -l < "$LOG")" -eq 1 ]
        grep -qF "pulls/7/reviews -f event=APPROVE -f commit_id=$tip" "$LOG"
    done
    for login in operator contributor; do
        : > "$LOG"
        "$gate" github 7 autopilot --allow-merge --dry-run | sign
        LOGIN=$login "$gate" github 7 autopilot --allow-merge | grep -qF 'PR: #7 (https://github.com/team/project/pull/7)'
        [ "$(wc -l < "$LOG")" -eq 2 ]
        if [ "$login" = contributor ]; then grep -qF 'issues/7/comments' "$LOG"; else grep -qF 'pulls/7/reviews -f event=APPROVE' "$LOG"; fi
        tail -1 "$LOG" | grep -qF -- "-X PUT repos/team/project/pulls/7/merge -f merge_method=squash -f sha=$tip"
    done
)
merge_gate_cases
merge_gate_result=$?
if [ "$merge_gate_result" -eq 0 ]; then
    ok 'GH-105: signed direct and autopilot merges, gate order, read-only modes and approval races'
else
    bad 'GH-105 merge consent' "fixture exited $merge_gate_result"
fi
