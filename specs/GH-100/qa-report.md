# QA report — GH-100
Verdict: PASS

Implementation: `ca2d62ffb2` · Base: `origin/main` (`d651cefabb`).

## UC coverage

| UC | Requirement | Evidence in `evals/harness/selftest.sh` | Verified |
|---|---|---|---|
| UC-1 | Label an explicit stop only when the runtime enforces the cap | The Claude API cap is `limit_exhausted` with attempt 1; the subscription and OMP cases are not cap stops. | Automated |
| UC-2 | Record an unavailable required tool and keep the existing stop | The missing guard leaves only `implement:FAIL` with `missing_tool`; the pre-existing test confirms the model never starts. | Automated |
| UC-3 | Separate structured runtime errors from ambiguous data | Claude execution and OMP error signals produce `runtime_error`; misleading model text produces `unknown`. The exact reason enum is asserted. | Automated |
| UC-4 | Distinguish terminal quality gates from nonterminal scope warnings | Terminal scope and `verify` failures record `quality_gate`; a scope warning leaves a null reason. The archived task and manifest preserve the `verify` entry. | Automated |
| UC-5 | Count each selected failure once, equally in live and archive mode | The same query produces identical expected counts from live records and retained archive paths; successful and legacy cases are included in the fixtures. | Automated |
| UC-6 | Use only the current attempt and preserve archive tie-breaking | Real retry appends a different cause; the query ignores stale phases and selects archive paths by highest attempt, then newest archive date. | Automated |

Covered: 6/6 UCs automated · 0 manual-only · 0 failing.

## Test suites

Tiers (new named checks): unit 0 / integration 14 / e2e 0. The assertions cover persisted runner and archive records and the same jq report used by `/sdlc:retro`.

| Check | Result |
|---|---|
| Scoped execution of the GH-100 cases and their enclosing scenarios in `evals/harness/selftest.sh` | `28 passed, 0 failed`; 0 skipped in the exercised cases. |
| Separate scratch run: real `aisdlc add` / `run` / `retry`, with offline Claude and three archive entries | Attempt 1 stopped at the cap; attempt 2 had a runtime error; attempt 3 failed before any phase. The archive retained attempt 3 and both views printed `unknown: unknown=1`. The first archive's task record was byte-for-byte unchanged. |
| `bash -n` on `plugins/sdlc/bin/aisdlc`, `evals/harness/selftest.sh` and `evals/harness/stub-claude` | Exit 0 for each file. |
| `docker run --pull=never --rm -v "$PWD:/mnt:ro" -w /mnt koalaman/shellcheck:stable -S warning plugins/sdlc/bin/aisdlc evals/harness/selftest.sh evals/harness/stub-claude` | Exit 0; no warnings. |
| `make eval-dry`; `CI= make -o validate-slopguard validate` | Both passed; the latter includes `104 passed, 0 failed` in the SDLC plugin tests. `retro.md` is 219 of 220 allowed lines. |
| `git diff --numstat origin/main...HEAD` and the runner's `In:` path matcher | 159 added lines / 5 files / 2 modules, within 290 / 6 / 2. See advisory below. |

## Findings

1. **[Minor, scope metadata]** `specs/GH-100/spec.md:18–20` describes the implementation in prose but does not name its file paths in `In:`. The path matcher marks all five files as undeclared. Each file implements or tests a use case and is named in Context; none is out of approved behavioral scope.

## Not verified

- The full `make selftest` and full project validation timed out during implementation; QA reran the affected selftest scenarios and the SDLC validation target. Full CI is not claimed green.
- Paid providers or a live model executing `/sdlc:retro`; exercised the shipped jq filter directly from offline runner/archived records. Verification map: none; no browser surface.
