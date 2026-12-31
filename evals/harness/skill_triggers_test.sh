#!/usr/bin/env bash
# Offline: feed synthetic events to the classifier, then run the public modes with a local CLI stub.
set -uo pipefail
# shellcheck source=/dev/null
. "$(dirname "${BASH_SOURCE[0]}")/skill-triggers.sh"
WORK=$(mktemp -d) || exit 1
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
ok()  { printf '  ok    %s\n' "$1"; PASS=$((PASS+1)); }
bad() { printf '  FAIL  %s: %s\n' "$1" "$2"; FAIL=$((FAIL+1)); }

init='{"type":"system","subtype":"init","tools":["Skill"],"plugins":[{"name":"sdlc"}],"skills":["sdlc:task-router"]}'
text='{"type":"assistant","message":{"content":[{"type":"text","text":"PRIVATE used task-router"},{"type":"tool_use","name":"Read","input":{"path":"PRIVATE/task-router/SKILL.md"}}]}}'
call='{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"sdlc:task-router","args":"PRIVATE"}}]}}'
end='{"type":"result","subtype":"success","is_error":false,"result":"PRIVATE"}'

score_case() {
    local name=$1 expected=$2 want=$3 reason=$4 obs
    shift 4
    obs=$(printf '%s\n' "$@" | extract_observation task-router) || { bad "$name" 'parser failed'; return; }
    if jq -e --argjson expected "$expected" --arg want "$want" --arg reason "$reason" \
        "$SCORE"'. + {skill:"task-router",should_trigger:$expected} | score==$want and (.reason // "")==$reason' \
        <<< "$obs" >/dev/null; then ok "$name"; else bad "$name" "$obs"; fi
}
score_case 'namespaced hit' true TP '' "$init" "$call" "$end"
score_case 'bare name on a negative query' false FP '' "$init" "${call/sdlc:/}" "$end"
collision=$(jq -c '.skills += ["task-router"]' <<< "$init")
score_case 'bare hit could be a built-in' true unscorable ambiguous_skill "$collision" "${call/sdlc:/}" "$end"
score_case 'ambiguous negative is not FP' false unscorable ambiguous_skill "$collision" "${call/sdlc:/}" "$end"
score_case 'qualified call resolves collision' true TP '' "$collision" "${call/sdlc:/}" "$call" "$end"
score_case 'no call despite collision' false TN '' "$collision" "$text" "$end"
score_case 'foreign plugin does not match' true FN '' "$init" "${call/sdlc:/other:}" "$end"
score_case 'prose and Read are not activations' true FN '' "$init" "$text" "$end"
score_case 'observed empty set amid diagnostics' false TN '' 'CLI diagnostic' "$init" "$text" "$end"
score_case 'no init' false unscorable truncated "$text" "$end"
score_case 'interrupted after a hit' true unscorable truncated "$init" "$call"
score_case 'no assistant observation' false unscorable invalid_stream "$init" "$end"
score_case 'malformed event' false unscorable invalid_stream "$init" '{"type":' "$text" "$end"
score_case 'invalid Skill payload' false unscorable invalid_stream "$init" "${call/sdlc:task-router/PRIVATE ARG}" "$end"
score_case 'budget exhausted' true unscorable run_error "$init" "$call" "${end/success/error_max_budget_usd}"
score_case 'API failure' false unscorable run_error "$init" "$text" "${end/false/true}"
score_case 'unsupported host' false unscorable unsupported_runtime "${init/Skill/Read}" "$text" "$end"
score_case 'unexpected plugin' false unscorable not_isolated "$(jq -c '.plugins += [{name:"other"}]' <<< "$init")" "$text" "$end"
score_case 'runtime built-ins are not user plugins' false TN '' "$(jq -c '.plugins += [{name:"privacy",source:"privacy@builtin",path:"builtin"}]' <<< "$init")" "$text" "$end"
score_case 'external tools violate isolation' false unscorable not_isolated "$(jq -c '.tools += ["Bash"]' <<< "$init")" "$text" "$end"
score_case 'skill unavailable' false unscorable skill_not_loaded "${init/task-router/harness-eval}" "$text" "$end"
score_case 'slash_commands fallback' true TP '' "${init/skills/slash_commands}" "$call" "$end"

SKILLS_DIR="$WORK/skills"
# shellcheck disable=SC2034  # Used by the sourced main.
OUT_ROOT="$WORK/results"
mkdir -p "$WORK/bin" "$SKILLS_DIR"/{task-router,harness-eval}/agents
export PATH="$WORK/bin:$PATH" ANTHROPIC_API_KEY=offline-fixture PRIVATE_TRACKER_VAR=PRIVATE
printf '%s\n' "$init" | jq -c '.skills += ["sdlc:harness-eval"]' > "$WORK/bin/init"
printf '%s\n' "$text" > "$WORK/bin/text"
printf '%s\n' "$call" "${call/sdlc:/}" "$call" > "$WORK/bin/calls"
printf '%s\n' "$end" > "$WORK/bin/end"
cat > "$WORK/bin/claude" <<'STUB'
#!/usr/bin/env bash
set -eu
if [ "$1" = --version ]; then echo '1.2.3 (test)'; exit; fi
base=$(dirname "$0")
[ -z "${PRIVATE_TRACKER_VAR:-}" ] && [ -z "$(ls -A)" ] || exit 3
case "$*" in *should_trigger*|*SECRET_NOTE*|*'#'*) exit 4 ;; esac
cat "$base/init"
case "${!#}" in
    PRIVATE-call) cat "$base/calls" ;;
    PRIVATE-text) cat "$base/text" ;;
    PRIVATE-cut) cat "$base/calls"; exit 0 ;;
    PRIVATE-timeout) exit 124 ;;
    PRIVATE-fail) cat "$base/text" "$base/end"; exit 1 ;;
    *) exit 5 ;;
esac
cat "$base/end"
STUB
chmod +x "$WORK/bin/claude" || exit 1
[ "$(command -v claude)" = "$WORK/bin/claude" ] || exit 1
fixture="$SKILLS_DIR/task-router/agents/eval-set.json"
cat > "$fixture" <<'DATA'
[{"query":"PRIVATE-call","should_trigger":true,"note":"SECRET_NOTE"},
 {"query":"PRIVATE-text","should_trigger":false}]
DATA
out="$WORK/pass.jsonl"
keys='["case","model","observed","outcome","reason","runtime","runtime_version","set","should_trigger","skill","skills","ts"]'
if report1=$(main --model stub --skill task-router --out "$out") &&
    jq -se --argjson k "$keys" 'all(.[]; keys==$k and .runtime_version=="1.2.3") and
        map(.outcome)==["TP","TN"] and map(.observed)==[["task-router"],[]]' "$out" >/dev/null &&
    ! grep -Eq 'PRIVATE|SECRET_NOTE' "$out" "$out.manifest.json" && [[ $report1 != *PRIVATE* ]]; then
    ok 'TP/TN pass, calls deduplicated and only observation fields retained'
else bad 'isolated run' "$report1"; fi
cat > "$SKILLS_DIR/harness-eval/agents/eval-set.json" <<'DATA'
[{"query":"PRIVATE-cut","should_trigger":true},{"query":"PRIVATE-fail","should_trigger":false},
 {"query":"PRIVATE-timeout","should_trigger":false}]
DATA
rc=0; live=$(main --model stub --skill task-router,harness-eval) || rc=$?
files=("$OUT_ROOT"/*.jsonl)
replay_rc=0; replay=$(main --classify "${files[0]}") || replay_rc=$?
if [ "$rc" = 1 ] && [ "$replay_rc" = 1 ] && [[ $live == *"$replay" && $live == *$'total\t1\t0\t0\t1\t3'* ]] &&
    jq -se 'map(.reason)==[null,null,"truncated","run_error","timeout"]' "${files[0]}" >/dev/null; then
    ok 'unscorable alone fails; CLI status, timeout and truncated stream survive offline replay'
else bad 'unscorable + replay' "$rc: $live / $replay_rc: $replay"; fi
jq 'map(.should_trigger |= not)' "$fixture" > "$WORK/flip" && mv "$WORK/flip" "$fixture"
rc=0; misses=$(main --model stub --skill task-router --out "$WORK/misses") || rc=$?
if [ "$rc" = 1 ] && [[ $misses == *'task-router#0  FP  observed: task-router'*'task-router#1  FN'* ]]; then
    ok 'misses alone fail with case IDs and observed names'
else bad 'FP/FN report' "$misses"; fi
reject() {
    local label=$1 part=$2 err rc=0
    shift 2
    err=$(main "$@" 2>&1) || rc=$?
    if [ "$rc" = 2 ] && [[ $err == *"$part"* ]]; then ok "$label"; else bad "$label" "$rc $err"; fi
}
reject 'no implicit paid model' '--model is required'
reject 'empty model' '--model is required' --model ''
reject 'no unknown set' 'unknown skill' --model stub --skill unknown
reject 'no arbitrary path' 'invalid skill' --model stub --skill ../other
reject 'no zero cap' 'budget' --model stub --budget 0
reject 'no duplicate charges' 'duplicate skill' --model stub --skill task-router,task-router
reject 'no overwrite' 'cannot create' --model stub --skill task-router --out "$out"
for prefix in / -; do
    printf '[{"query":"%srun","should_trigger":true}]' "$prefix" > "$fixture"
    reject "reject $prefix prefix" 'task-router#0' --model stub --skill task-router
done
partial="$WORK/partial.jsonl"
head -1 "$out" > "$partial"
reject 'no evidence of planned run' 'missing run manifest' --classify "$partial"
cp "$out.manifest.json" "$partial.manifest.json"
reject 'interrupted after a correct prefix' 'incomplete or extra' --classify "$partial"
head -1 "$out" >> "$partial"
reject 'duplicate hides missing case' 'duplicate case' --classify "$partial"
for field in model set skills runtime_version case; do
    jq -c --arg field "$field" 'if .case=="task-router#1" then .[$field]="task-router#2" else . end' "$out" > "$partial"
    reject "mismatched $field" 'differs from manifest' --classify "$partial"
done
jq -c '.should_trigger |= not | .outcome=(if .should_trigger then "FN" else "FP" end)' "$out" > "$partial"
reject 'changed expectations' 'differs from manifest' --classify "$partial"
printf '{"query":"PRIVATE"}\n' >> "$out"
reject 'reject foreign record at line 3' ':3 is not an observation record' --classify "$out"
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
