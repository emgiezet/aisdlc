# QA report — GH-110
Verdict: PASS

Scope: issue #110, trigger data and descriptions. The assertion checks *both* sets for each exact query; a missing or duplicated query also fails.

| Scenario | task-router | harness-eval | Evidence |
|---|---|---|---|
| Every session loads all conventions | true | false | Exact-query jq comparison passed |
| Cost per generated pull request | false | true | Exact-query jq comparison passed |
| Mixed examples | 4 positive / 4 negative | 4 positive / 4 negative | `make eval-dry` passed for all 13 sets |

Both marketplace skill lists matched one another and the Makefile. All four expected labels matched, none skipped. The descriptions and rationale route by cause, not the word “cost”. No new test tier: these are data cases in the existing offline eval sets.

## Not verified

No paid model activation. This verifies the labels supplied to the evaluator, not which tool a model selects.
