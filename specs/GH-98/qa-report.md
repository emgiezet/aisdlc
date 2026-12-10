# QA report — GH-98
Verdict: PASS

Implementation: `5a26a88a67` · Base: `origin/main` (`d651cefabb`).

## UC coverage

| UC | Requirement | Evidence in `evals/harness/run_test.sh` | Verified |
|---|---|---|---|
| UC-1 | Last compatible gradeable baseline on a different harness | Newest compatible row wins; newer same-harness and cross-runtime/model/scenario records do not mask it. | Automated |
| UC-2 | No baseline, rerun, or ungradeable cell | Changed inputs, empty ledger, missing runtime, same harness and ungradeable cells assert the exact verdict and unavailable deltas. | Automated |
| UC-3 | A faster, cheaper failure is still a regression | Expected exit 1, `PASS→FAIL REGRESSED`, and signed negative deltas in the same row. | Automated |
| UC-4 | Known zero differs from unavailable cost | Ledger and rendered report assertions cover explicit Claude/OMP zero, missing phase usage, subscription and no-task cases. | Automated |
| UC-5 | Unknown historical price does not displace a baseline | Absent and unconfirmed historical zero show `n/a` for cost while preserving verdict/time; confirmed prior zero allows a numeric delta. | Automated |
| UC-6 | Totals count only known costs | Fully known zero, partial spend and all-unknown totals assert exact coverage and grading counts. | Automated |

Covered: 6/6 UCs automated · 0 manual-only · 0 failing.

## Test suites

Tiers (net new named checks): unit 0 / integration 14 / e2e 0. The approved UCs require integration evidence: compare persisted ledger rows and runtime artifacts with the rendered report and exit code. The tests use scratch files and do not call model providers.

| Check | Result |
|---|---|
| `bash evals/harness/run_test.sh` | `18 passed, 0 failed` at the base → `32 passed, 0 failed` at HEAD; 0 skipped. |
| `bash -n evals/harness/run.sh` and `bash -n evals/harness/run_test.sh` | Both exit 0. |
| `docker run --pull=never --rm -v "$PWD:/mnt:ro" -w /mnt koalaman/shellcheck:stable -S warning evals/harness/run.sh evals/harness/run_test.sh` | Exit 0; no warnings. |
| `make eval-dry` | 13 trigger sets passed; `harness-eval` has 4 positive and 3 negative cases. |
| Scratch CLI smoke: `main --model sonnet` via the real runner with offline model stubs | Exit 1 for the intentional regression; it selected the older matching Claude record over the newer OMP record, printed `-$0.0750` and `PASS→FAIL REGRESSED`, and left the pre-run ledger prefix byte-for-byte unchanged. Total: `$0.1000 (2/2 costs known)`. |
| Scratch CLI smoke: `AISDLC_BILLING=subscription main --model sonnet --scenario pass` | Exit 0; cost and cost delta `n/a`, total `n/a (0/1 costs known)`, verdict `PASS→PASS`; appended ledger cost `null` with `cost_observed:false`. |
| Scope check using the runner's `In:` matcher and `git diff --numstat origin/main...HEAD` | All three implementation files declared; 229 added lines / 3 files / 2 modules, within 240 / 3 / 2. |

## Findings

None.

## Not verified

- Live model/provider usage or pricing. No paid evals were run; offline fixtures and stubs verify the report's handling of supplied telemetry.
- `verification map: none`; no browser surface or UI acceptance criteria.
