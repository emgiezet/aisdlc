---
ticket: GH-98
title: "Compare harness-eval verdict, cost and time on matching baselines"
status: approved
stacks: [bash, instructions]
---

# GH-98 — Comparable harness-eval results

Source: https://github.com/emgiezet/aisdlc/issues/98

## Problem

Harness maintainers cannot tell from one eval report whether an instruction change improved cost or time without degrading quality. A baseline from a different runtime can yield a false regression or improvement. Treating unavailable cost as zero can also report savings that were not measured.

## Scope

In:
- Baseline selection, per-cell comparison, cost availability and run totals in `evals/harness/run.sh`.
- Offline report and ledger tests in `evals/harness/run_test.sh`; document how to read the comparison and cost coverage in `plugins/sdlc/skills/harness-eval/SKILL.md`.

Out:
- Changes to queue billing or pricing, runner selection, model roles, runtime configuration, scoring, or pass/fail policy.
- New scenarios, changes to the sandbox or digest definitions, dashboard, paid API calls and rewriting historical `evals/harness/results.jsonl`.

Change budget: 240 added lines, 3 files, 2 modules

## Context

- `evals/harness/run.sh`: `harness_fingerprint`, `inputs_fingerprint`, `record_cell`, `baseline_delta`, `assert_run_identity`, `main` and its pre-run ledger snapshot.
- `plugins/sdlc/bin/aisdlc`: `cmd_add` cost initialization and `run_phase` cost aggregation; per-phase result files and `omp_result` event normalization distinguish reported usage from a default where source evidence exists.
- `evals/harness/run_test.sh`: scratch ledger and report fixtures. `evals/harness/results.jsonl`: existing positive-cost rows without a provenance flag.
- Baseline identity is the recorded `(scenario, model, inputs, runtime)` tuple, not proof of the provider's exact model build. Keep the existing scenario and harness digests.
- For cost provenance, a new cell with an observed amount carries `cost_observed: true`; missing or unconfirmed cost carries `cost_observed: false`. Existing positive numeric costs remain readable. A historical zero without the marker is ambiguous. A queue-initialized or runtime-defaulted zero is not evidence that spend was reported; accept a zero only when source billing telemetry confirms it. These are conservative compatibility rules added during spec drafting.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | eval operator | Generate a report where the pre-run ledger contains several gradeable results | Use the last appended gradeable result with matching scenario, model, input digest and non-empty recorded runtime, and a different harness digest. Newer reruns on the current harness, results on another runtime/input/model/scenario, and ungradeable results do not mask it. | integration |
| UC-2 | eval operator | Generate a report without an eligible baseline | Verdict comparison is `new` if no gradeable record on the matching identity exists, `same harness` if only that harness matches, and `—` if the current result is ungradeable. A missing runtime cannot match and is never inferred as `claude`. Time and cost deltas are `n/a` in all three cases. | integration |
| UC-3 | eval operator | Compare a current `FAIL` against a matched `PASS` where elapsed time and spend both fell | The same row shows `PASS→FAIL REGRESSED` and the signed deltas `current − baseline` in seconds and USD (e.g. `−5s`, `−$0.0500`); favorable deltas do not alter the verdict or exit status. | integration |
| UC-4 | eval operator | Report a batch containing confirmed zero spend, null or missing spend, and cells that never reached a billable phase | Confirmed zero is numeric `0` in the ledger and displays as `$0.0000`; absent, subscription-only or unconfirmed spend is JSON `null` and displays as `n/a`. The availability marker agrees with each written value. | integration |
| UC-5 | eval operator | Compare a new result with a selected historical result whose price is absent or stored as an unconfirmed zero | Cost delta is `n/a` even if current spend is known; verdict and elapsed-time comparisons still use that selected baseline. With an explicitly observed zero or a historical positive cost, a numeric delta is available when the other side is also known. | integration |
| UC-6 | eval operator | Read run totals for mixed, all-known (including true zero), or entirely unknown costs | Sum only known costs, label a partial total with known-cost coverage `N/total`, and display total cost as `n/a` when `N=0`. Existing graded, ungradeable and cell-identity accounting stays intact. | integration |

## Non-functional

- Append-only ledger: prior bytes stay unchanged. Current-run cells never serve as each other's baselines. Do not mix the pre-run snapshot with newly appended rows.
- Use temporary ledgers and offline fixtures for acceptance tests. Run `bash -n` on changed scripts and `bash evals/harness/run_test.sh`; also run `make eval-dry` for the skill update.

## Open questions

None.
