# QA report — GH-111
Verdict: PASS

| Condition | Offline verification |
|---|---|
| Only assistant Skill calls count | Synthetic events covered TP/FP/FN/TN, text, file reads, foreign prefixes, repeated calls and interrupted streams. |
| Built-in name collision | Bare positive and negative cases were unscorable. A qualified hit still counted once and no call remained a true negative. |
| Replay integrity | A successful prefix, duplicate ID hiding a missing case, absent manifest, inconsistent labels, model, runtime version, digests and case ID all failed validation. Complete runs replayed with the original outcomes. |
| Isolation and privacy | Claude Code with a loopback Messages server exposed Skill, not general shell or file tools. The fixture observed duplicate calls, empty tool sets and an HTTP 400. Neither queries nor notes were retained in the test ledger or manifest. |

`evals/harness/skill_triggers_test.sh`: 44 passed, 0 failed. `node --test evals/harness/skill_triggers_host_test.mjs`: 1 passed, 0 skipped. Bash syntax, ShellCheck, Node syntax, missing-model refusal, `make eval-dry` and `CI= make validate` passed (725 + 18 + 44 + 104 assertions).

## Not verified

No paid model calls or access to a user's live account. The host test measures event transport, not routing quality. The manifest checks consistency, not authenticity against intentional edits to both files.
