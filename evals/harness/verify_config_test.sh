#!/usr/bin/env bash
# SDLC-013: installed helper + real profile/config files + sandbox admission, all offline.
set -uo pipefail
TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$TEST_DIR/../.." && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/aisdlc-verify-config-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PASS=0 FAIL=0
ok() { printf '  ok    %s\n' "$1"; PASS=$((PASS + 1)); }
bad() { printf '  FAIL  %s: %s\n' "$1" "$2"; FAIL=$((FAIL + 1)); }
mkdir -p "$WORK/installed/bin" "$WORK/project/.claude"
cp "$REPO_ROOT/plugins/sdlc/bin/verify-config" "$WORK/installed/bin/"
HELPER="$WORK/installed/bin/verify-config"
P="$WORK/project"
profile() { cat > "$P/.claude/sdlc.md"; }
expect() {
    local name="$1" expected="$2" result="$3" rc="$4"
    if [ "$rc" -eq 0 ] && [ "$(jq -c . <<<"$result")" = "$expected" ]; then ok "$name";
    else bad "$name" "rc=$rc result=$result"; fi
}

profile <<'PROFILE'
## Stacks and verification
| Stack | Paths | Lint / format | Types / static | Tests |
|-------|-------|---------------|----------------|-------|
| shell | `src/` | `lint .` | — | `test .` |
- **One command that runs everything:** `printf "all checks" && true`
PROFILE
out="$("$HELPER" --write "$P")"; rc=$?
expect 'UC-6: init writes the actual all-in-one command instead of stack checks' \
    '{"verify":["printf \"all checks\" && true"]}' "$(cat "$P/.aisdlc/config.json")" "$rc"
expect 'UC-6: installed helper returns the applied proposal' \
    '{"verify":["printf \"all checks\" && true"]}' "$out" "$rc"

rm "$P/.aisdlc/config.json"
profile <<'PROFILE'
## Elsewhere
| ignored | ignored | `do not use` | `do not use` | `do not use` |
## Stacks and verification
| Stack | Paths | Lint / format | Types / static | Tests |
|-------|-------|---------------|----------------|-------|
| bash | `src/` | `lint .` · `format .` | `types .` (local: `alternate types`) | `test unit`<br>`test integration` |
| node | `ui/` | — | `none` | `node --test` (when installed) |
| placeholders | `x/` | `bash -n <files>` | `<!-- example command -->` | none |
<!-- `ignored comment`
| comment | comment | `ignored lint` | `ignored type` | `ignored tests` |
-->
| pipes | `x/` | `printf x | cat` | `printf y \| cat` | `touch sentinel` |
- **One command that runs everything:** `none`
## Test conventions
| ignored | ignored | `do not use` | `do not use` | `do not use` |
PROFILE
out="$(cd "$P" && "$HELPER" --write .)"; rc=$?
expect 'UC-7: split cells in row order, skip placeholders and annotations, retain shell pipelines' \
    '{"verify":["lint .","format .","types .","test unit","test integration","node --test","printf x | cat","printf y | cat","touch sentinel"]}' \
    "$(cat "$P/.aisdlc/config.json")" "$rc"
[ ! -e "$P/sentinel" ] && ok 'UC-7: deriving commands never executes them' || bad 'UC-7 command execution' 'sentinel exists'

# A missing all-in-one field must fall back just like an explicit none.
rm "$P/.aisdlc/config.json"
sed '/One command that runs everything/d' "$P/.claude/sdlc.md" > "$WORK/no-whole.md"
mv "$WORK/no-whole.md" "$P/.claude/sdlc.md"
missing="$("$HELPER" "$P")"; rc=$?
expect 'UC-7: absent all-in-one command uses the same table' "$(jq -c . <<<"$out")" "$missing" "$rc"
[ ! -e "$P/.aisdlc/config.json" ] && ok 'UC-8: proposal mode creates no config' || bad 'UC-8 read-only' 'created config'

cp "$REPO_ROOT/plugins/sdlc/templates/sdlc.md" "$P/.claude/sdlc.md"
out="$("$HELPER" --write "$P" 2>"$WORK/empty.err")"; rc=$?
expect 'UC-7: raw template commands and comment examples are not executable proposals' '{"verify":[]}' "$out" "$rc"
grep -q 'aisdlc add refuses.*until it is set' "$WORK/empty.err" && ok 'UC-7: empty derivation reports the queue block' \
    || bad 'UC-7 warning' "$(cat "$WORK/empty.err")"

# Real repository profile, not a separately maintained copy of its command.
cp "$REPO_ROOT/.claude/sdlc.md" "$P/.claude/sdlc.md"
printf '{"budget":0.01,"model":"operator-choice"}\n' > "$P/.aisdlc/config.json"
cp "$P/.aisdlc/config.json" "$WORK/before.json"
out="$("$HELPER" "$P")"; rc=$?
expect 'UC-8: update derives a proposal from the actual repository profile' '{"verify":["CI= make validate"]}' "$out" "$rc"
cmp -s "$WORK/before.json" "$P/.aisdlc/config.json" && ok 'UC-8: update check leaves existing file byte-identical' \
    || bad 'UC-8 check mutation' 'config changed'
"$HELPER" --write "$P" >/dev/null
jq -e '.budget == 0.01 and .model == "operator-choice" and .verify == ["CI= make validate"]' "$P/.aisdlc/config.json" >/dev/null \
    && ok 'UC-8: applying proposal adds only the absent key' || bad 'UC-8 merge' "$(cat "$P/.aisdlc/config.json")"
for value in '["operator command"]' '[]' 'null' '"operator legacy value"'; do
    printf '{ "verify" : %s, "budget" : 0.01 }\n' "$value" > "$P/.aisdlc/config.json"
    cp "$P/.aisdlc/config.json" "$WORK/before.json"
    out="$("$HELPER" "$P" 2>/dev/null)"; rc=$?
    expect "UC-8: existing $value has no replacement proposal" '{}' "$out" "$rc"
    "$HELPER" --write "$P" >/dev/null 2>&1
    cmp -s "$WORK/before.json" "$P/.aisdlc/config.json" && ok "UC-8: existing $value stays byte-identical after write" \
        || bad 'UC-8 overwrite' "$value changed"
done
# Exercise the exact update flow: other missing defaults, then an actual Phase 7 stamp.
# Whole-file expected output proves that raw values (not merely their decoded JSON) survive.
raw_case=0
while IFS= read -r value; do
    raw_case=$((raw_case + 1))
    value="$(printf '%s' "$value" | sed 's/@TAB@/\	/g; s/@NL@/\
/g')"
    raw_body() {
        printf '{"harness_version" : "%s", "budget":0.0100e+0,\n' "$1"
        printf ' "decoy":{"verify":["nested"],"harness_version":"nested-old"},\n'
        printf ' "text":"escaped \\"verify\\": [} and harness_version",\n'
        printf ' "verify"\t: %s\n' "$value"
    }
    raw_body old > "$WORK/body"
    { cat "$WORK/body"; printf '}\n'; } > "$P/.aisdlc/config.json"
    cp "$P/.aisdlc/config.json" "$WORK/raw-before.json"
    defaults='{"budget":5,"workers":3,"model":"operator-safe"}'
    out="$("$HELPER" --defaults "$defaults" --stamp new "$P")"; rc=$?
    expect "UC-8 raw $raw_case: check proposes defaults and a real stamp" \
        '{"workers":3,"model":"operator-safe","harness_version":"new"}' "$out" "$rc"
    cmp -s "$WORK/raw-before.json" "$P/.aisdlc/config.json" \
        && ok "UC-8 raw $raw_case: check is byte-identical with defaults and stamp" \
        || bad "UC-8 raw $raw_case check" 'config changed'
    "$HELPER" --write --defaults "$defaults" "$P" >/dev/null 2>&1; rc=$?
    { cat "$WORK/body"; printf ',"workers":3,"model":"operator-safe"}\n'; } > "$WORK/raw-expected.json"
    [ "$rc" -eq 0 ] && cmp -s "$WORK/raw-expected.json" "$P/.aisdlc/config.json" \
        && ok "UC-8 raw $raw_case: missing defaults preserve every original byte" \
        || bad "UC-8 raw $raw_case defaults" "rc=$rc $(cat "$P/.aisdlc/config.json")"
    "$HELPER" --write --stamp new "$P" >/dev/null 2>&1; rc=$?
    { raw_body new; printf ',"workers":3,"model":"operator-safe"}\n'; } > "$WORK/raw-expected.json"
    [ "$rc" -eq 0 ] && cmp -s "$WORK/raw-expected.json" "$P/.aisdlc/config.json" \
        && ok "UC-8 raw $raw_case: actual stamp changes only the top-level version value" \
        || bad "UC-8 raw $raw_case stamp" "rc=$rc $(cat "$P/.aisdlc/config.json")"
    "$HELPER" --write --defaults "$defaults" --stamp new "$P" >/dev/null 2>&1; rc=$?
    [ "$rc" -eq 0 ] && cmp -s "$WORK/raw-expected.json" "$P/.aisdlc/config.json" \
        && ok "UC-8 raw $raw_case: repeated update is byte-identical" \
        || bad "UC-8 raw $raw_case idempotence" "rc=$rc config changed"
done <<'VALUES'
[ "test -s README.md" ]
[@TAB@  "printf \"quoted\"; printf '\\\\path\\n'"@TAB@]
[@NL@    "test -s README.md",@NL@@TAB@"printf \"[]{} , : verify\"; printf '\\u263a'"@NL@  ]
{ "verify" : [ "nested" ], "harness_version" : "not the stamp" }
null
[ ]
VALUES
unset -f raw_body

# Escaped top-level keys, nested stamp values, UTF-8 and CRLF must not fool span selection.
printf '{\r\n "harness_versio\\u006e" : {"old":[1,{"verify":"decoy"}]},\r\n "ver\\u0069fy" : [ "printf café", "printf \\"quoted\\"" ]\r\n}\r\n' > "$P/.aisdlc/config.json"
"$HELPER" --write --stamp new "$P" >/dev/null 2>&1; rc=$?
printf '{\r\n "harness_versio\\u006e" : "new",\r\n "ver\\u0069fy" : [ "printf café", "printf \\"quoted\\"" ]\r\n}\r\n' > "$WORK/raw-expected.json"
[ "$rc" -eq 0 ] && cmp -s "$WORK/raw-expected.json" "$P/.aisdlc/config.json" \
    && ok 'UC-8: decoded top-level keys locate stamp without touching escaped verify or CRLF' \
    || bad 'UC-8 escaped keys' "rc=$rc $(cat "$P/.aisdlc/config.json")"

# No trailing newline is a valid original format, including during creation of the stamp.
printf '{"verify" : [ "echo untouched" ]}' > "$P/.aisdlc/config.json"
"$HELPER" --write --defaults '{"workers":3}' --stamp new "$P" >/dev/null; rc=$?
printf '{"verify" : [ "echo untouched" ],"workers":3,"harness_version":"new"}' > "$WORK/raw-expected.json"
[ "$rc" -eq 0 ] && cmp -s "$WORK/raw-expected.json" "$P/.aisdlc/config.json" \
    && ok 'UC-8: absent stamp and defaults preserve a config without a final newline' \
    || bad 'UC-8 final newline' "rc=$rc $(cat "$P/.aisdlc/config.json")"

# A decoy verify never suppresses derivation of the absent top-level verify.
printf '{"nested":{"verify":["not actual"]},"text":"verify","harness_version":"old"}\n' > "$P/.aisdlc/config.json"
"$HELPER" --write --defaults '{"workers":3}' --stamp new "$P" >/dev/null; rc=$?
expect 'UC-8: absent top-level verify derives actual profile despite decoys and combined stamp' \
    '{"nested":{"verify":["not actual"]},"text":"verify","harness_version":"new","workers":3,"verify":["CI= make validate"]}' \
    "$(cat "$P/.aisdlc/config.json")" "$rc"

# Reject an invented verify in defaults before any side effects or version stamping.
cp "$P/.aisdlc/config.json" "$WORK/invalid-before.json"
out="$("$HELPER" --write --defaults '{"verify":["invented"]}' --stamp bad "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == *'without verify'* ]] &&
    cmp -s "$WORK/invalid-before.json" "$P/.aisdlc/config.json" \
    && ok 'UC-8: invalid defaults cannot replace verify or stamp a failed update' \
    || bad 'UC-8 defaults rejection' "rc=$rc $out"
for invalid in '[]' 'null' 'broken'; do
    out="$("$HELPER" --write --defaults "$invalid" --stamp bad "$P" 2>&1)"; rc=$?
    [ "$rc" -eq 2 ] && cmp -s "$WORK/invalid-before.json" "$P/.aisdlc/config.json" \
        && ok "UC-8: invalid $invalid defaults leave config and version untouched" \
        || bad 'UC-8 malformed defaults' "rc=$rc $out"
done
cp "$P/.aisdlc/config.json" "$WORK/before.json"
# A present key is independent of the profile; a missing source must fail before writing.
rm "$P/.claude/sdlc.md"
"$HELPER" --write "$P" >/dev/null 2>&1
cmp -s "$WORK/before.json" "$P/.aisdlc/config.json" && ok 'UC-8: existing key needs no profile' \
    || bad 'UC-8 existing source' 'config changed'
printf '{}\n' > "$P/.aisdlc/config.json"
out="$("$HELPER" --write "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == *'.claude/sdlc.md not found'* ]] && [ "$(cat "$P/.aisdlc/config.json")" = '{}' ] \
    && ok 'UC-8: missing profile fails without inventing verification commands' || bad 'UC-8 missing source' "rc=$rc $out"
out="$("$HELPER" --write --defaults '{"workers":3}' --stamp bad "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [ "$(cat "$P/.aisdlc/config.json")" = '{}' ] \
    && ok 'UC-8: missing profile prevents partial defaults and version stamp' \
    || bad 'UC-8 incomplete update' "rc=$rc $out"
printf '[]\n' > "$P/.aisdlc/config.json"
out="$("$HELPER" --write "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && [[ "$out" == *'not a JSON object'* ]] && [ "$(cat "$P/.aisdlc/config.json")" = '[]' ] \
    && ok 'UC-8: invalid config is not overwritten' || bad 'UC-8 invalid config' "rc=$rc $out"

printf '{}\n{}\n' > "$P/.aisdlc/config.json"
cp "$P/.aisdlc/config.json" "$WORK/multiple.json"
out="$("$HELPER" --write --stamp bad "$P" 2>&1)"; rc=$?
[ "$rc" -eq 2 ] && cmp -s "$WORK/multiple.json" "$P/.aisdlc/config.json" \
    && ok 'UC-8: multiple JSON documents fail without writing or stamping' \
    || bad 'UC-8 multiple documents' "rc=$rc $out"

# New init/update config creation uses this same path, with no generic verify defaults.
cp "$REPO_ROOT/.claude/sdlc.md" "$P/.claude/sdlc.md"
rm "$P/.aisdlc/config.json"
"$HELPER" --defaults '{"model":"chosen","harness_version":"initial"}' "$P" > "$WORK/new-proposal.json"; rc=$?
[ "$rc" -eq 0 ] && [ ! -e "$P/.aisdlc/config.json" ] \
    && ok 'UC-8: complete new-config proposal is read-only' \
    || bad 'UC-8 new-config proposal' "rc=$rc config created"
"$HELPER" --write --defaults '{"model":"chosen","harness_version":"initial"}' "$P" >/dev/null; rc=$?
expect 'UC-6: sole writer creates defaults and derives verify from the actual profile' \
    '{"model":"chosen","harness_version":"initial","verify":["CI= make validate"]}' \
    "$(cat "$P/.aisdlc/config.json")" "$rc"

# Follow the documented sandbox recipe through admission, not a paid worker run.
make -s -C "$REPO_ROOT" sandbox SANDBOX_DIR="$WORK/sandbox" >"$WORK/sandbox.log" 2>&1; rc=$?
mkdir -p "$WORK/bin"
ln -s "$TEST_DIR/stub-claude" "$WORK/bin/claude"
if [ "$rc" -eq 0 ] &&
    jq -e '.verify == ["make verify"]' "$WORK/sandbox/.aisdlc/config.json" >/dev/null &&
    [ -z "$(git -C "$WORK/sandbox" ls-tree -r --name-only HEAD -- .aisdlc)" ]; then
    ok 'UC-11: sandbox verification is local state outside its baseline commit'
else bad 'UC-11 sandbox state' "rc=$rc $(cat "$WORK/sandbox.log")"; fi
out="$(PATH="$WORK/bin:$PATH" AISDLC_RUNTIME=claude AISDLC_STUB_TRACE="$WORK/model.log" \
    "$REPO_ROOT/plugins/sdlc/bin/aisdlc" add SBX-1 --repo "$WORK/sandbox" --model haiku --no-pr --plugin-dir 2>&1)"; rc=$?
if [ "$rc" -eq 0 ] && [ ! -e "$WORK/model.log" ] &&
    jq -e '.phases == ["implement","qa","scope-check","verify"] and .status == "queued"' \
        "$WORK/sandbox"/.aisdlc/tasks/*/task.json >/dev/null; then
    ok 'UC-11: documented add --no-pr queues with verify and no paid calls'
else bad 'UC-11 sandbox admission' "rc=$rc $out"; fi
printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
