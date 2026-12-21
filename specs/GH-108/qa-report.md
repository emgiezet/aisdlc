# QA report — GH-108
Verdict: PASS

## Coverage

- Agent registration: the real required-files target rejects each of the three missing agents and the first missing command, skill and template entries; both real SessionStart payloads advertise conditional scribe collection.
- Merge-buddy host transport: the real Claude CLI loads `/sdlc:merge-buddy` from this plugin. A loopback synthetic controller executes the shipped read-only dispatch selector, then collects inline without `model_roles` or synchronously dispatches the installed `sdlc:sdlc-scribe` agent with the key present.
- Both host variants execute real profile and descriptor reads plus the local descriptor's `list-prs`, `get-pr` and `get-pr-checks` shell bodies against a disposable file-backed tracker. Assertions inspect returned tracker title, comment, mergeability and check data, not instruction text. The delegated compact result excludes raw comment and body markers.
- Every selector case and both host cases compare complete project contents and paths before and after; no changes occurred. The controller emits only Read, Bash and Agent calls, and permits only the named tracker read operations. Disposable PRs reuse read-only HEAD operations from the checkout; no git setup or mutation is performed.
- Selector edges: missing file/key, unrelated keys, empty/configured roles, present-null/present-false values, malformed JSON, non-object JSON, empty input and multiple JSON documents. Invalid config returns 2, without guessed dispatch or writes.
- The host test selects `check-merge` when that operation exists in the installed local descriptor, retaining compatibility with the independent #114 field-collection change. Neither merge classification nor the four gate definitions changed here.

## Exact verification

Executed offline with Claude CLI `2.1.346`; all controller responses stayed on a loopback Messages server, using an isolated HOME/config directory, a synthetic API key and blocked external proxies. No paid model calls.

| Command | Result |
|---|---|
| `node --check plugins/sdlc/tests/merge_buddy_dispatch_test.mjs` | Exit 0 |
| `node --test plugins/sdlc/tests/merge_buddy_dispatch_test.mjs` | 13 passed, 0 failed, 0 skipped; 11 selector cases and 2 real-host cases; final run 3.48 s |
| `bash plugins/sdlc/tests/agent_registration_test.sh` | 13 passed, 0 failed |
| `bash -n plugins/sdlc/bin/scribe-dispatch` | Exit 0 |
| `docker run --pull=never --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable -S warning plugins/sdlc/bin/scribe-dispatch` | Exit 0; no warnings |
| `wc -l plugins/sdlc/commands/merge-buddy.md` | 83 lines, below the 220-line budget |

Cross-PR check: the same host test passed 13/13 in a throwaway checkout combining #113–#120.
Both dispatch paths used the installed `check-merge 41 merge-buddy` instead of `get-pr`
and `get-pr-checks`. The test verifies the returned PR, base, head and entry, keeps private
comments out of the result, and compares the fixture before and after the command.

## Not verified

- Real model attention, instruction following, gate judgement and report quality: the controller chooses deterministic tool calls and synthetic final text. This is host-transport evidence, not a model-quality evaluation.
- No production tracker, paid model, other CLI version or alternate host was exercised.
- The queue selftest does not drive model delegation. `CI= make validate` passed (725 + 18 + 117).
