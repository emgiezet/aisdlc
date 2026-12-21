# QA report — GH-106
Verdict: PASS

The offline checks and 26 live runs passed. No `specs/GH-106/spec.md` is present in this
checkout, so the coverage below maps the review requests rather than inventing UC IDs.

## Coverage

| Review requirement | Evidence | Result |
|---|---|---|
| Only an explicit final standalone approval completes review | `review_outcome_cases`: plain and chain-marker approval, Claude result-object and array envelopes, omp event stream | PASS |
| Missing, empty, unknown, contradictory, duplicate, non-standalone, quoted or non-final verdicts fail closed | Matching runner fixtures assert failed task, retained implementation/worktree, diagnostic and blocked PR release | PASS |
| `NEEDS HUMAN` overrides approval, before or after it | Both orderings plus standalone materials failure and omp materials failure | PASS |
| A failed process/envelope or zero-turn review cannot approve | Error-envelope, nonzero-exit and zero-turn fixtures | PASS |
| Changes requested remain distinct from blocked review | Exact error, `changes-requested` label, observed review and release comment asserted | PASS |
| Lock release never invents an approval | Blocked and successful local releases assert no formal review record. The success comment carries the recommendation. Two stub-GitHub cases assert exact pipeline labels and no review/approval call. | PASS |
| Installed materials, not similarly named files in a consumer checkout | `review_materials_test.sh`: complete expected manifests, API selection, missing/empty rules and shadow files | PASS |
| Root lookup resolves installed aliases and rejects a plugin physically inside the PR | Installation-directory alias, relative/absolute executable link chain, external launcher pointing inside the consumer checkout | PASS |
| Profile symlink policy is explicit and enforced | Both review and QA reject linked profiles, linked profile directories and empty profiles; documentation states the policy | PASS |
| Wrappers preserve blocked outcomes and do not reuse an earlier approval | Both clients stopped on missing materials, including an old approval followed by missing GraphQL rules in `fix-pr`. | PASS |
| Dispatch compatibility and merge headroom | Ordinary, adversarial and QA dispatch exercised on both clients. Review command is 216/220 lines on the tested branch. | PASS |

Runner coverage: 20 stub-driven integration fixtures, plus two stub-GitHub release-helper
cases, producing **63 passed, 0 failed, 0 skipped**. The materials resolver suite reports
**1 aggregate passed, 0 failed, 0 skipped**. The integration-heavy distribution is deliberate:
unit-only parsing checks cannot prove worktree retention, task state and tracker handoff.

## Exact verification

Run from the PR checkout:

```bash
bash -n plugins/sdlc/bin/aisdlc plugins/sdlc/bin/review-materials \
  evals/harness/selftest.sh evals/harness/stub-claude \
  plugins/sdlc/tests/review_materials_test.sh
```

Exit 0.

```bash
docker run --pull=never --rm -v "$PWD:/mnt" -w /mnt \
  koalaman/shellcheck:stable -S warning \
  plugins/sdlc/bin/aisdlc plugins/sdlc/bin/review-materials \
  evals/harness/selftest.sh evals/harness/stub-claude \
  plugins/sdlc/tests/review_materials_test.sh
```

Exit 0, no warnings.

```bash
AISDLC_ARCHIVE=off AISDLC_SELFTEST_GROUP=review evals/harness/selftest.sh
```

Exit 0: `63 passed, 0 failed, 0 skipped`. Uses only stub Claude, omp and GitHub executables.

```bash
/bin/bash -c 'TESTS_DIR="$PWD/plugins/sdlc/tests"; PASS=0; FAIL=0;
  ok() { printf "ok %s\n" "$1"; PASS=$((PASS + 1)); };
  bad() { printf "FAIL %s: %s\n" "$1" "$2"; FAIL=$((FAIL + 1)); };
  source "$TESTS_DIR/review_materials_test.sh";
  printf "%d passed, %d failed, 0 skipped\n" "$PASS" "$FAIL";
  [ "$FAIL" -eq 0 ]'
```

Exit 0: `1 passed, 0 failed, 0 skipped`.

```bash
wc -l plugins/sdlc/commands/review.md
```

Output: `216 plugins/sdlc/commands/review.md`, leaving four lines under the command budget.

## Live verification

At `5b7ea026db`, OMP 19.6.1 loaded the plugin with `--plugin-dir`; Codex CLI 0.177.4
used the command files by path with `exec --ephemeral --sandbox workspace-write`.
Both used `gpt-6.1-sol` at low effort in disposable consumer projects with a local
tracker and a separate installation. The same 13 scenarios passed on each client:

- Ordinary, REST, GraphQL and spec-only reviews detected the seeded regressions.
  REST ran two passes. Spec-only stayed inline even with `--adversarial`.
- Profile and discovery QA both detected a weak assertion that missed an exit code
  of 7. A fresh worker passed the corrected test and reported the absolute profile path.
- Missing installed review rules blocked direct review and all four wrappers. A
  stale GraphQL approval did not authorize a new verdict. Blocked runs retained
  the checkout, released the lock and recorded no new approval. `fix-issue` left
  redundant release comments, but no active lock.

## Not verified

- Codex exposed dispatch and results, not private receipts. OMP exposed those receipts.
  The wrapper tests resumed at review handoff, not full implementation or CI repair.
- Real GitHub mutations, host plugin discovery, or production operations. GitHub release
  behavior was tested only against the existing offline stub.
- Full queue selftest and post-merge deployment. `CI= make validate` passed (725 + 18 + 105), as did `make eval-dry`.
- macOS execution of the portable symlink lookup.
- Spec UC traceability: no GH-106 spec was supplied in this checkout.
