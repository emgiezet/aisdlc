# QA report — SDLC-013
Verdict: GAPS

All focused offline checks passed. The installed deterministic helper closes the profile-to-config
coverage gap without paid calls. The original spec still requests live `/sdlc:init` and
`/sdlc:update` runs; those were not performed. The spec remains draft, and its original
130-added-line / 7-file change budget has not been changed or waived; the requested helper
and regression coverage exceed that budget.

## Coverage

| Criteria | Evidence | Result |
|---|---|---|
| UC-1 | Focused `selftest.sh` admission cases: absent config/key, empty array, non-array, non-string and blank entries; queue/tracker unchanged and no readiness call. Tabs, newlines and mixed comma/whitespace lists also deny; explicit empty lists cannot bypass admission. | PASS |
| UC-2 | Valid configuration queues; mixed separators produce identical normalized phase/model snapshots and actual worker phase sequence. | PASS |
| UC-3 | `--force` and `--no-pr` cannot bypass verification admission; `--no-pr` cannot enqueue an empty task. | PASS |
| UC-4 | Explicit `implement,qa` queues without `verify` configuration. | PASS |
| UC-5 | Help includes the `verify` command array and correctly says `--no-pr` retains scope-check/verify rather than stopping at QA. | PASS |
| UC-6 | `verify_config_test.sh`: helper copied outside the project writes the actual profile's all-in-one command, not the table commands. Init instructions run this installed helper with `--write`. | PASS offline; live command not run |
| UC-7 | Installed helper exercises table ordering, split command cells, pipelines, absent/none all-in-one field, placeholder/comment/annotation exclusion, no command execution, empty result and queue-blocking warning. | PASS offline; live handover not run |
| UC-8 | Update's read-only proposal is derived from the actual repository profile; applying adds only the absent key. Existing command arrays, `[]`, null and legacy values remain byte-identical; missing profile and invalid root config fail without overwrite. Update instructions use proposal mode before approval and `--write` afterward. | PASS offline; live command not run |
| UC-9 | Direct issue, forced issue and pull denials preserve both claimable issues and queue; no lost-claim retry. Includes mixed-separator forced issue cases. | PASS |
| UC-10 | Named selftest assertions: disappearing commands and a command exiting 3 persist verify FAIL and never start ship. | PASS |
| UC-11 | Real `make sandbox` in scratch space: `verify: ["make verify"]` is outside the baseline commit; the documented `add --no-pr --plugin-dir` queues through admission with a stub runtime and retains verify. | PASS |

## Exact verification

Run from the PR checkout. No full validation, full selftest, paid API, production operation,
commit or publish operation was run in the assigned worktree. Git operations performed by the
tests were confined to disposable fixture repositories.

```bash
bash -n plugins/sdlc/bin/aisdlc plugins/sdlc/bin/verify-config \
  evals/harness/selftest.sh evals/harness/verify_config_test.sh
docker run --pull=never --rm -v "$PWD:/mnt" -w /mnt \
  koalaman/shellcheck:stable -S warning plugins/sdlc/bin/aisdlc \
  plugins/sdlc/bin/verify-config evals/harness/selftest.sh \
  evals/harness/verify_config_test.sh
evals/harness/verify_config_test.sh
wc -l plugins/sdlc/commands/init.md plugins/sdlc/commands/update.md
```

- Syntax and ShellCheck: no diagnostics.
- Installed helper and sandbox regressions: **24 passed, 0 failed**.
- Command budgets: init **220** lines; update **214** lines (both within 220).
- No tests skipped. No pre-change baseline was rerun.

The focused queue subset used the existing selftest fixtures and the entire SDLC-013 admission
block plus its two UC-10 cases, stopping before unrelated verify cases:

```bash
HARNESS_DIR="$PWD/evals/harness"
REPO_ROOT="$PWD"
AISDLC="$PWD/plugins/sdlc/bin/aisdlc"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/aisdlc-013-focused.XXXXXX")"
STUB_DIR="$WORK/bin"
mkdir -p "$STUB_DIR"
ln -s "$HARNESS_DIR/stub-claude" "$STUB_DIR/claude"
ln -s "$HARNESS_DIR/stub-omp" "$STUB_DIR/omp"
export PATH="$STUB_DIR:$PATH" AISDLC_RUNTIME=claude
source <(awk '/^PASS=0/{active=1} /^# Hide any host-installed/{active=0} active' "$HARNESS_DIR/selftest.sh")
source <(awk '/^local_issue\(\)/{active=1} active{print} active && /^}/{exit}' "$HARNESS_DIR/selftest.sh")
HELP_OUT="$("$AISDLC" help 2>&1)"
source <(awk '/^printf .*SDLC-013: verify configuration/{active=1} /^verify_case nouc /{exit} active' "$HARNESS_DIR/selftest.sh")
printf '\nFocused queue assertions: %d passed, %d failed\nScratch evidence: %s\n' "$PASS" "$FAIL" "$WORK"
[ "$FAIL" -eq 0 ]
```

Result: **37 passed, 0 failed**, plus the nested helper suite's **24 passed, 0 failed**.
Scratch evidence from this run: `/tmp/aisdlc-013-focused.nrKSvo`.

## Not verified

- Paid/live model execution of `/sdlc:init` and `/sdlc:update`, including the Phase 4 model-written
  empty-configuration handover. Only their deterministic installed helper was executed.
- Running sandbox implementation phases or the sandbox's complete `make verify`; UC-11 was
  checked through admission as requested, not by running a paid worker.
- Real tracker/production operations. `CI= make validate` passed (725 + 18 + 104); GitHub's runner-and-fixture job passed.
- Human spec approval or an updated change budget. Neither was modified.
