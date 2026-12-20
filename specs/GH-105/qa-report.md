# QA report — GH-105
Verdict: PASS

Scope: PR #114 review fixes, verified offline. There is no GH-105 `spec.md` in this
checkout; the review requirements are the acceptance source. No spec approval changed.
PASS covers the shipped code and focused fixtures, not a configured production deployment.

## Coverage

| Review requirement | Evidence |
|---|---|
| Agent paths cannot approve or merge, even with a valid signature | Real helper requests for direct merge, flagged/unflagged autopilot and merge-buddy; unchanged tracker, Git HEAD and full project-file fingerprint; no mutating GitHub calls |
| Separate protected operator context, not a shell-regex security boundary | Operator policy rejects same/wrong UID, unknown project, wrong provider/repository, writable policy/ancestor/executable/signers, policy symlink and nonprivate HOME/checkout; unmodified helper cannot use fixture trust anchors |
| Own clean credentials and executable search path | Successful finalization ignores inherited agent HOME, GH config/tokens, SSH socket, proxy, Git-config injection, secret variable and a poisoned PATH; real local commit succeeds without executing a rejecting Git hook |
| Signed explicit merge and autopilot flows retained | Real disposable OpenSSH keys verify direct local/GitHub and flagged GitHub autopilot success; absent/untrusted/revoked signer, incorrect repo/PR/base/head/action/entry and removed signature refuse |
| Existing gates and head pinning retained | Ordered label/check/conflict/QA failures, unknown mergeability, approval/head race and signature revocation stop squash; successful API merge includes the approved SHA |
| Complete QA reads and actual report recognition | Earlier comment pages or absent pagination metadata refuse; quotes, fences, examples, standalone verdicts, a header without its own verdict and an unframed local excerpt cannot pass; later stray PASS cannot override GAPS |
| Safe failed-squash approval handling | Stateful GitHub fixture starts with unrelated approved review 777; failed squash/recheck dismisses only new review 101, retaining 777; ambiguous creation and failed dismissal preserve approval/journal and block retry |
| Local failure recovery | Real squash followed by failed commit records no approval, preserves a recovery journal and blocks retry; successful local commit records approval and merged status together |
| Guard defence in depth | 19 denial shapes in both Claude and Grok payload formats, including standalone CLI, quoted/env/chain variants, REST/GraphQL, file-sourced approval bodies and operator-finalizer invocation; five read/request-only controls remain allowed |
| Existing callers/hosts | Grok/Claude hook contract and omp adapter suites pass |

## Exact verification

Run from the assigned PR worktree:

```sh
bash -n plugins/sdlc/bin/merge-gate plugins/sdlc/hooks/guard plugins/sdlc/tests/merge_gate_test.sh
docker run --pull=never --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable -S warning plugins/sdlc/bin/merge-gate plugins/sdlc/hooks/guard plugins/sdlc/tests/merge_gate_test.sh
TMPDIR="$PWD/plugins/sdlc/tests" bash plugins/sdlc/tests/merge_gate_test.sh
TMPDIR="$PWD/plugins/sdlc/tests" bash plugins/sdlc/tests/grok_hook_test.sh
TMPDIR="$PWD/plugins/sdlc/tests" node --test plugins/sdlc/tests/omp_adapter_test.mjs
wc -l plugins/sdlc/commands/{merge,autopilot,update}.md plugins/sdlc/templates/trackers/{github,local,TEMPLATE}.md
wc -l plugins/sdlc/commands/merge-buddy.md
```

Results: syntax and ShellCheck exit 0; merge regression **1 aggregate passed, 0 failed**;
hook contract **8 passed, 0 failed**; omp adapter **6 passed, 0 failed, 0 skipped**.
The merge aggregate includes every case listed above; it is not a claim of separate unit-test
counts. Final command sizes: merge 81, autopilot 90, update 216, merge-buddy 67 lines (limit 220).
Tracker templates: github 113, local 116, TEMPLATE 67 lines (limit 120).

The fixture relocates protected trust anchors and the filesystem ancestor boundary to a
private temporary installation and uses a stub GitHub API. Git operations and detached SSH
signature creation/verification are real and disposable. Nothing calls a live GitHub write.

`CI= make validate` passed (725 + 18 + 105), as did `make eval-dry`. Three local tracker
release cases covered blocked, changes requested and approved recommendations. Only a
request for changes created a review record; a positive recommendation stayed in the comment.

## Not verified

- Actual separate OS accounts, root-owned installation/policy, private canonical local tracker,
  GitHub token isolation, protected-branch permissions and real review dismissal/merge. These
  require administrator setup; exact local/GitHub prerequisites and operator commands are in
  `docs/ai-sdlc.md` under **Signed merge consent**. No host configuration was changed.
- No paid model run of merge/autopilot/update, production approval, review dismissal or merge.
- BSD/macOS permission-tool fallbacks; verification ran on Linux.
