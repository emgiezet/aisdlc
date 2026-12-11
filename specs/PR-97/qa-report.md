# QA report — PR-97
Verdict: PASS

Verified the acceptance criteria in the draft spec against the bundle from `9dbdeb3`. This report does not approve the spec. Verification map: none.

## UC coverage

| UC | Automated check in `qa/verify_bundle.py` | Observed |
|---|---|---|
| UC-1 | `test_uc_1_audit` | npm audit found zero vulnerabilities in the shipped lock. |
| UC-2 | `test_uc_2_strict_install_and_baseline` | Strict npm install succeeded on Node 24.0.2 with lifecycle scripts disabled. The installed ESLint v9.39.5 matched the tool lock and loaded the baseline for the TypeScript fixture. |
| UC-3 | `test_uc_3_publication_hold` | All 16 versions introduced relative to `d651cef` predate the cutoff. The newest was minimatch 11.0.10, published `2026-11-30T19:39:15.988Z`. |

## Suite output

`python3 specs/PR-97/qa/verify_bundle.py` (Node 24.0.2, npm 11.19.0):

```text
found 0 vulnerabilities
PR-97 UC-1: npm audit passed
added 293 packages in 2s
PR-97 UC-2: strict install passed; ESLint v9.39.5 loaded the TypeScript baseline
PR-97 UC-3: 16 new versions within hold; newest minimatch@11.0.10 at 2026-11-30T19:39:15.988000+00:00
```

3 passed, 0 failed, 0 skipped. The [validate job](https://github.com/emgiezet/aisdlc/actions/runs/48194228907/job/147929665979) and [runner-and-fixture job](https://github.com/emgiezet/aisdlc/actions/runs/48194228907/job/147929665619) were both `SUCCESS` on the dependency-change head `9dbdeb3`. The validate job includes `SLOPGUARD_IT_REQUIRE=1 make tool-integration`, which fails on any skipped tool.

Tiers (new tests): unit 0 / integration 3 / e2e 0. No application logic changed; the checks need the real installed bundle or registry data.

## Findings

No acceptance failures. npm warned that ESLint 9.39.5 is no longer supported upstream. The major upgrade is outside this patch.

## Not verified

- The strict install was not independently repeated on Node 22.18.0; the original PR description reports a pass.
- The linked CI run predates this documentation and QA-only follow-up. Check CI again on the final head before merging.
