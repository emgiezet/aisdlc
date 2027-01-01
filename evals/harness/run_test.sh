#!/usr/bin/env bash
# run_test.sh — the eval's measurement spine, tested offline. No aisdlc, no claude, no API cost.
#
# Sources run.sh for its functions (main does not run when sourced) and points the run log, the
# ledger and the baseline at scratch files, so the committed results.jsonl is never touched.
# shellcheck disable=SC2034  # MODELS, SCENARIOS, HARNESS_FP are read by the sourced functions
set -uo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=/dev/null
. "$TEST_DIR/run.sh"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/aisdlc-run-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
RUN_LOG="$WORK/run.jsonl"
LEDGER="$WORK/ledger.jsonl"
BASELINE="$WORK/baseline.jsonl"
HARNESS_FP="cccccccccccccccc"

PASS=0
FAIL=0
ok()   { printf '  ok    %s\n' "$1"; PASS=$((PASS + 1)); }
bad()  { printf '  FAIL  %s: %s\n' "$1" "$2"; FAIL=$((FAIL + 1)); }

# A minimal tree carrying every harness path, one file each.
make_tree() {
    local root="$1" p
    for p in $HARNESS_PATHS; do
        case "$p" in
            *.md) mkdir -p "$root/$(dirname "$p")"; printf 'policy\n' > "$root/$p" ;;
            *)    mkdir -p "$root/$p"; printf 'x\n' > "$root/$p/file.md" ;;
        esac
    done
}

# --------------------------------------------------------------------------- #
printf 'harness_fingerprint\n'
make_tree "$WORK/tree"
fp1="$(harness_fingerprint "$WORK/tree")"
fp2="$(harness_fingerprint "$WORK/tree")"
printf 'policy!\n' > "$WORK/tree/evals/fixtures/sandbox/CLAUDE.md"
fp3="$(harness_fingerprint "$WORK/tree")"
if [ "${#fp1}" -eq 16 ] && [ "$fp1" = "$fp2" ] && [ "$fp1" != "$fp3" ]; then
    ok "stable across calls, moves when the sandbox CLAUDE.md changes"
else
    bad "fingerprint stability" "fp1=$fp1 fp2=$fp2 fp3=$fp3"
fi

make_tree "$WORK/partial"
rm -rf "$WORK/partial/plugins/sdlc/skills"
err="$( (harness_fingerprint "$WORK/partial") 2>&1 >/dev/null)"; rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$err" | grep -q 'harness surface missing: plugins/sdlc/skills'; then
    ok "a missing harness path stops with its name"
else
    bad "missing path" "rc=$rc err=$err"
fi

# --------------------------------------------------------------------------- #
printf '\ninputs_fingerprint\n'
mkdir -p "$WORK/scen-a" "$WORK/other/scen-b"
printf '{"ticket":"SBX-1"}\n' | tee "$WORK/scen-a/scenario.json" > "$WORK/other/scen-b/scenario.json"
printf 'spec\n' | tee "$WORK/scen-a/spec.md" > "$WORK/other/scen-b/spec.md"
ia="$(inputs_fingerprint "$WORK/scen-a")"
ib="$(inputs_fingerprint "$WORK/other/scen-b")"
[ -n "$ia" ] && [ "$ia" = "$ib" ] \
    && ok "same files in differently named directories digest identically" \
    || bad "inputs path independence" "a=$ia b=$ib"

# --------------------------------------------------------------------------- #
printf '\nrecord_cell\n'
: > "$RUN_LOG"; : > "$LEDGER"
record_cell go-endpoint haiku 1111111111111111 no-task ERROR false "" "" null 7 ""
jq -e '.gradeable == false and .assertions_passed == null and .assertions_failed == null
       and .cost_usd == null and .cost_observed == false' "$RUN_LOG" >/dev/null \
    && ok "an ungradeable cell records null assertions, never 0" \
    || bad "ungradeable nulls" "$(cat "$RUN_LOG")"

: > "$RUN_LOG"; : > "$LEDGER"
printf '{"old":true}\n' > "$LEDGER"
record_cell go-endpoint haiku 1111111111111111 "done" FAIL true 3 2 0.25 41 claude
keys='["aisdlc_version","assertions_failed","assertions_passed","cost_observed","cost_usd","gradeable","harness",
       "inputs","model","runtime","scenario","seconds","status","ts","verdict"]'
if [ "$(wc -l < "$RUN_LOG")" -eq 1 ] && [ "$(wc -l < "$LEDGER")" -eq 2 ] \
    && [ "$(sed -n 2p "$LEDGER")" = "$(cat "$RUN_LOG")" ] \
    && [ "$(sed -n 1p "$LEDGER")" = '{"old":true}' ] \
    && jq -e --argjson k "$keys" \
        '(keys == $k) and .harness == "cccccccccccccccc" and .assertions_passed == 3
         and .assertions_failed == 2 and .cost_usd == 0.25 and .cost_observed == true and .seconds == 41' \
        "$RUN_LOG" >/dev/null; then
    ok "one line appended to run log and ledger, history kept, every key present"
else
    bad "record_cell append" "run=$(cat "$RUN_LOG") ledger=$(cat "$LEDGER")"
fi

# --------------------------------------------------------------------------- #
printf '\nassert_run_identity\n'
MODELS="haiku"
SCENARIOS="go-endpoint ui-flow"
printf '{"scenario":"go-endpoint","model":"haiku"}\n' > "$RUN_LOG"
out="$(assert_run_identity)"; rc=$?
[ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q 'missing cell: ui-flow × haiku' \
    && ok "a cell that never ran fails the run and is named" \
    || bad "identity missing" "rc=$rc out=$out"

printf '{"scenario":"go-endpoint","model":"haiku"}\n{"scenario":"go-endpoint","model":"haiku"}\n' > "$RUN_LOG"
SCENARIOS="go-endpoint"
out="$(assert_run_identity)"; rc=$?
[ "$rc" -ne 0 ] \
    && printf '%s' "$out" | grep -q 'duplicate cell: go-endpoint × haiku — one record overwrote another' \
    && ok "a duplicated cell fails the run and is named" \
    || bad "identity duplicate" "rc=$rc out=$out"

printf '{"scenario":"go-endpoint","model":"haiku"}\n{"scenario":"ui-flow","model":"haiku"}\n' > "$RUN_LOG"
SCENARIOS="go-endpoint ui-flow"
out="$(assert_run_identity)"; rc=$?
[ "$rc" -eq 0 ] && [ -z "$out" ] \
    && ok "one record per requested cell passes silently" \
    || bad "identity complete" "rc=$rc out=$out"

# --------------------------------------------------------------------------- #
printf '\nreport comparison\n'
I=1111111111111111; A=aaaaaaaaaaaaaaaa; B="$HARNESS_FP"
SCENARIOS=go-endpoint
prior() {
    jq -nc --arg i "$1" --arg h "$2" --arg v "$3" --argjson extra "${4:-null}" '
        {scenario:"go-endpoint", model:"haiku", inputs:$i, harness:$h, runtime:"claude",
         gradeable:true, verdict:$v, seconds:12, cost_usd:0.1} + $extra'
}
check_delta() {
    local label="$1" expected="$2" verdict="$3" runtime="${4-claude}" out row rc
    local gradeable=true pass=1 fail=0 assertions=1/1 expected_rc=0
    case "$verdict" in
        FAIL) pass=0; fail=1; assertions=0/1; expected_rc=1 ;;
        ERROR) gradeable=false; assertions=—; expected_rc=1 ;;
    esac
    : > "$RUN_LOG"
    record_cell go-endpoint haiku "$I" "done" "$verdict" "$gradeable" "$pass" "$fail" 0.05 7 "$runtime"
    out="$(report_run)"; rc=$?
    row="$(awk '/^go-endpoint / {$1=$1; print}' <<<"$out")"
    [ "$rc" -eq "$expected_rc" ] \
        && [ "$row" = "go-endpoint haiku ${runtime:-n/a} $verdict $assertions \$0.0500 7 $expected" ] \
        && ok "$label" || bad "$label" "exit=$rc row=$row"
}

prior "$I" "$A" FAIL > "$BASELINE"
check_delta "UC-1: FAIL on another harness, PASS now → improved" '-5s -$0.0500 FAIL→PASS improved' PASS
prior "$I" "$A" PASS > "$BASELINE"
check_delta "UC-3: cheaper and faster FAIL stays REGRESSED" '-5s -$0.0500 PASS→FAIL REGRESSED' FAIL
check_delta "same verdict on another harness → unchanged arrow" '-5s -$0.0500 PASS→PASS' PASS
prior "2222222222222222" "$A" FAIL > "$BASELINE"
check_delta "UC-2: a prior on edited inputs is not comparable" 'n/a n/a new' PASS
prior "$I" "$B" FAIL > "$BASELINE"
check_delta "UC-2: a prior on this harness is a rerun, not a comparison" 'n/a n/a same harness' PASS
{ prior "$I" "$A" FAIL; prior "$I" "$B" PASS; } > "$BASELINE"
check_delta "UC-1: a newer rerun does not hide the older different-harness baseline" '-5s -$0.0500 FAIL→PASS improved' PASS
{
    prior "$I" "$A" PASS
    prior "$I" "$A" FAIL
    for fields in '{"runtime":"omp"}' '{"scenario":"ui-flow"}' '{"model":"sonnet"}'; do
        prior "$I" "$A" PASS "$fields"
    done
} > "$BASELINE"
check_delta "UC-1: newest compatible different-harness row wins over other runtimes, models and scenarios" \
    '-5s -$0.0500 FAIL→PASS improved' PASS
prior "$I" "$A" ERROR '{"gradeable":false}' > "$BASELINE"
check_delta "UC-2: an ungradeable prior is no baseline" 'n/a n/a new' PASS
: > "$BASELINE"
check_delta "UC-2: an empty ledger → new" 'n/a n/a new' PASS
prior "$I" "$A" PASS > "$BASELINE"
check_delta "UC-2: an ungradeable current cell has no delta" 'n/a n/a —' ERROR
prior "$I" "$A" PASS '{"runtime":""}' > "$BASELINE"
check_delta "UC-2: empty recorded runtimes cannot match" 'n/a n/a new' PASS ""
check_delta "UC-2: a missing prior runtime is not inferred as Claude" 'n/a n/a new' PASS
for fields in '{"cost_usd":null}' '{"cost_usd":0}'; do
    { prior "$I" "$A" FAIL; prior "$I" "$A" PASS "$fields"; } > "$BASELINE"
    check_delta "UC-5: unknown baseline cost does not mask verdict/time or pick an older baseline ($fields)" \
        '-5s n/a PASS→PASS' PASS
done
prior "$I" "$A" PASS '{"cost_usd":0,"cost_observed":true,"seconds":2}' > "$BASELINE"
check_delta "UC-5: recorded zero and faster baseline yield positive deltas" '+5s +$0.0500 PASS→PASS' PASS

printf '\nruntime cost provenance\n'
task="$WORK/task.json"
check_cost() {
    local label="$1" runtime="$2" wanted="$3" observed=true cost
    cost="$(task_cost "$task" "$runtime")"
    [ "$wanted" != null ] || observed=false
    : > "$RUN_LOG"
    record_cell go-endpoint haiku "$I" "done" PASS true 1 0 "$cost" 7 "$runtime"
    jq -e --argjson cost "$wanted" --argjson observed "$observed" \
        '.cost_usd == $cost and .cost_observed == $observed' "$RUN_LOG" >/dev/null \
        && ok "$label" || bad "$label" "$(cat "$RUN_LOG")"
}
printf '{"cost_usd":0,"sessions":[]}\n' > "$task"
check_cost "UC-4: task that never ran does not report initialized zero" claude null
printf '{"cost_usd":null,"billing":"subscription"}\n' > "$task"
check_cost "UC-4: subscription spend is unavailable" claude null
printf '{"cost_usd":0,"sessions":[{"phase":"implement"}]}\n' > "$task"
printf '{"num_turns":1}\n' > "$WORK/implement.json"
check_cost "UC-4: missing Claude result cost does not report defaulted zero" claude null
printf '{"num_turns":1,"total_cost_usd":0}\n' > "$WORK/implement.json"
check_cost "UC-4: explicit Claude zero survives in the ledger" claude 0
printf '{"type":"turn_end","message":{"usage":{"cost":{"total":0}}}}\n' > "$WORK/implement.json.stream.jsonl"
check_cost "UC-4: explicit OMP zero survives in the ledger" omp 0
printf '{"type":"turn_end","message":{}}\n' >> "$WORK/implement.json.stream.jsonl"
check_cost "UC-4: one missing OMP usage record prevents confirming a zero total" omp null

printf '\nreport totals\n'
check_total() {
    local label="$1" expected="$2" row="${3:-}" out
    out="$(report_run)"
    grep -Fxq "$expected" <<<"$out" && { [ -z "$row" ] || grep -Eq "$row" <<<"$out"; } \
        && ok "$label" || bad "$label" "$out"
}
: > "$RUN_LOG"; : > "$BASELINE"
record_cell go-endpoint haiku "$I" "done" PASS true 1 0 0 7 omp
check_total "UC-4 UC-6: confirmed zero is a known dollar amount in both row and total" \
    'total spend $0.0000 (1/1 costs known) · 1/1 graded scenario run(s) passing · 0 ungradeable' \
    '^go-endpoint +haiku +omp +PASS +1/1 +\$0\.0000 '
SCENARIOS='go-endpoint ui-flow js-formatter'
record_cell ui-flow haiku "$I" "done" PASS true 1 0 0.25 7 omp
record_cell js-formatter haiku "$I" no-task ERROR false "" "" null 7 ""
check_total "UC-6: known subtotal does not count unavailable costs as zero" \
    'total spend $0.2500 (2/3 costs known) · 2/2 graded scenario run(s) passing · 1 ungradeable'
: > "$RUN_LOG"; SCENARIOS=go-endpoint
record_cell go-endpoint haiku "$I" "done" PASS true 1 0 null 7 omp
check_total "UC-4 UC-6: unknown cell cost and total are both n/a" \
    'total spend n/a (0/1 costs known) · 1/1 graded scenario run(s) passing · 0 ungradeable' \
    '^go-endpoint +haiku +omp +PASS +1/1 +n/a '

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
