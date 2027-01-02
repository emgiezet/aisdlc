# QA report — GH-107
Verdict: PASS

| Condition | Evidence |
|---|---|
| Claude Code, automatic memory on | Control received seeded note and Write/Edit. Primary, adversarial and both repeat dispatches received neither the note nor earlier findings; tools: Read, Bash. |
| Claude Code, automatic memory off | Control and all passes lacked the note and edit tools. |
| omp | All four passes isolated; tools: read, grep, glob, bash, wait. |
| Non-default PR base | Disposable single-branch clone: fetching the named target and computing the merge base produced the same SHA as the local branch path. Missing local and remote targets both failed. |

`node --test plugins/sdlc/tests/reviewer_memory_test.mjs`: 3 passed, 0 failed, 0 skipped. The host fixtures inspect child requests against a loopback endpoint. `node --check`, `make eval-dry` and `CI= make validate` passed (725 + 18 + 104 assertions). The default, spec-only and stricter-verdict branches retain the existing command contract.

## Not verified

No paid model chose the branch, executed an autofix or combined verdicts. The fixtures test the host boundary, not the model's adherence to the instructions. Shell access is not a filesystem sandbox.
