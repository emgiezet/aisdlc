# QA report — GH-105
Verdict: PASS

Scope: single-account confirmation on PR #114. This checkout has no GH-105 spec; the acceptance source is issue #105 and the operator's request to use the existing account.

## Coverage

| Requirement | Evidence |
|---|---|
| Human confirmation outside the prompt | The installed helper displays the repository, PR number, base, full head SHA and entry point. The Linux dialog uses plain text with Cancel focused. A real Zenity run in an isolated Xvfb desktop showed those fields; Return cancelled, leaving the disposable local PR open with no review. |
| Stop without independent confirmation | Missing dialog executable, headless sessions, cancel, timeout, provider errors, typed stdin and unsupported flags cannot authorize an approval. No provisioned OS account, detached signature or stored permission is required or consumed. |
| Read-only paths | Direct and flagged previews and both merge-buddy variants leave a full project-file fingerprint unchanged. Unflagged autopilot stops before prompting. |
| Gates and consent scope | Label, required checks, mergeability and latest QA report are evaluated in order. Changed local and GitHub heads or newly failing checks during confirmation stop before writing. GitHub rechecks after approval and pins squash to the approved SHA. |
| QA and pagination | Incomplete comment history, malformed reports, quoted examples and stray verdicts cannot establish a PASS. |
| Recovery | A failed GitHub squash or post-approval recheck targets only the new review ID. Ambiguous writes and failed dismissal retain a pending journal. A failing local pre-commit hook prevents a recorded approval. Successful local squash records the actual commit and approval together. |
| Direct and flagged operation | Stubbed GitHub checks cover direct and flagged paths, including a self-authored PR where approval is only a comment. A real local Git fixture covers squash and lock recovery. The guard blocks standalone approval/merge command shapes in both wire formats. |

## Verification

- Bash syntax and Docker ShellCheck at warning level on `plugins/sdlc/bin/merge-gate`, `plugins/sdlc/hooks/guard` and `plugins/sdlc/tests/merge_gate_test.sh`: passed.
- `bash plugins/sdlc/tests/merge_gate_test.sh`: 1 aggregate passed, 0 failed. The fixture replaces the native dialog executable in a temporary copy and uses a stateful local GitHub adapter. No confirmation bypass is exposed in the shipped command.
- `CI= make validate`: 725 + 18 + 105 passed, 0 failed. `make eval-dry` passed.

## Not verified

No production approval, review dismissal or merge. No live model-driven merge. The macOS dialog was not run on Linux. Native acceptance was simulated in the regression suite; the real desktop smoke test exercised cancellation, not approval. The workflow assumes a trusted desktop and installation, not isolation from other software using the same account.
