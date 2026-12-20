# QA report — SDLC-013
Verdict: GAPS

All eleven functional criteria have passing evidence. The live Codex UC-8 failure is fixed:
existing `verify` bytes survive both defaults and version changes. The remaining gap is
scope approval: the spec is still draft and the changes exceed its 130-added-line / 7-file
budget. Neither the spec nor its budget was approved or waived by this run.

## Coverage

| Criteria | Evidence | Result |
|---|---|---|
| UC-1 | Focused `selftest.sh` admission cases: absent config/key, empty array, non-array, non-string and blank entries; queue/tracker unchanged and no readiness call. Tabs, newlines and mixed comma/whitespace lists also deny; explicit empty lists cannot bypass admission. | PASS |
| UC-2 | Valid configuration queues; mixed separators produce identical normalized phase/model snapshots and actual worker phase sequence. | PASS |
| UC-3 | `--force` and `--no-pr` cannot bypass verification admission; `--no-pr` cannot enqueue an empty task. | PASS |
| UC-4 | Explicit `implement,qa` queues without `verify` configuration. | PASS |
| UC-5 | Help includes the `verify` command array and correctly says `--no-pr` retains scope-check/verify rather than stopping at QA. | PASS |
| UC-6 | Both clients selected `make verify` over individual lint/test commands. | PASS |
| UC-7 | Both followed the two-stack order and skipped empty cells. With no commands they wrote `[]`, warned in Phase 4, and actual admission failed with exit 78. | PASS |
| UC-8 | Both proposed without writing, applied the missing key and preserved the original array bytes through defaults and a real version change. Offline regressions cover multiline arrays, escapes, nested keys, CRLF and missing final newline. | PASS |
| UC-9 | Direct issue, forced issue and pull denials preserve both claimable issues and queue; no lost-claim retry. Includes mixed-separator forced issue cases. | PASS |
| UC-10 | Named selftest assertions: disappearing commands and a command exiting 3 persist verify FAIL and never start ship. | PASS |
| UC-11 | Real `make sandbox` in scratch space: `verify: ["make verify"]` is outside the baseline commit; the documented `add --no-pr --plugin-dir` queues through admission with a stub runtime and retains verify. | PASS |

## Exact verification

Live rerun against PR code `3bd9feff32`: OMP 19.6.1 and Codex CLI 0.177.4, both with
`gpt-6.1-sol` at low effort. Fresh local projects, installed plugin outside each checkout,
no production tracker. OMP used `--plugin-dir` and `/sdlc:<command>`; Codex used
`exec --ephemeral --sandbox workspace-write` with the exact command file by path.

| Scenario | OMP | Codex |
|---|---|---|
| `init --yes`: aggregate verification command | PASS | PASS |
| `init --yes`: Shell lint/test, then JavaScript static/test | PASS | PASS |
| `init --yes`: empty profile and queue warning | PASS | PASS |
| `update --check`: missing key proposed, all input checksums unchanged | PASS | PASS |
| `update --yes`: add missing verify and stamp | PASS | PASS |
| `update --yes`: existing verify and changed version | PASS | PASS |
| `update --yes`: existing verify, missing workers and changed version | PASS | PASS |

In the last case, remove `workers`, set `harness_version` to `0.18.0`, and start with
`"verify":[ "test -s README.md" ]` in a compact JSON object. Both clients added `workers: 3`,
stamped `0.19.0` and preserved the exact bytes `[ "test -s README.md" ]`. The original
Codex run reformatted this array onto multiple lines despite preserving its JSON value.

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
- Installed helper and sandbox regressions: **65 passed, 0 failed**.
- `CI= make validate`: 725 + 18 + 104 passed. `make eval-dry` passed.
- Command budgets: init **220** lines; update **215** lines. Both are 220 after combining
  PRs #113–#120 in a disposable checkout, where validation and all 65 regressions also passed.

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

Earlier queue run: **37 passed, 0 failed**. The updated helper suite was rerun separately above.

## Not verified

- Codex marketplace discovery and live hosted tracker behavior. OMP also creates its own
  `.graymatter` cache; the read-only comparison checks the original project files.
- Running sandbox implementation phases or the sandbox's complete `make verify`; UC-11 was
  checked through admission as requested, not by running a paid worker.
- Human spec approval or an updated change budget. Neither was modified.
