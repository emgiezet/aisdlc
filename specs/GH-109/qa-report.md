# QA report — GH-109
Verdict: PASS

Scope: offline verification of PR #119 router-destination review fixes.

## Coverage

- The repository router passes with 12 rows, seven existing files, four installed commands and one genuine fallback.
- The installed-plugin fixture checks the raw bootstrap template, populated template, missing playbook, unknown command, external command, arbitrary relative documentation file and missing inputs.
- Regression coverage rejects blank, TODO, unquoted-path and incorrectly labelled final rows; a misspelled final command remains UNKNOWN. The canonical fallback fails outside the final position.
- Explicitly marked manual fallback explanations work only in the final position; a marker without an explanation fails.
- File explanations containing incidental slash commands cannot hide a missing primary file. Command arguments containing paths or slash commands do not become destinations. Multiple explicit files, commands or mixed destinations fail with NO-DEST.
- Every fixture invocation compares project file-tree SHA-256 fingerprints before and after the check.
- Both Codex adapters now distinguish file, command and fallback router destinations.

## Exact verification

All final checks below passed from the PR worktree:

```bash
bash -n plugins/sdlc/bin/router-check plugins/sdlc/tests/router_check_test.sh
bash -c 'ok() { printf "PASS %s\n" "$1"; }; bad() { printf "FAIL %s: %s\n" "$1" "$2"; exit 1; }; source plugins/sdlc/tests/router_check_test.sh'
plugins/sdlc/bin/router-check .
docker run --pull=never --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable -S warning plugins/sdlc/bin/router-check plugins/sdlc/tests/router_check_test.sh
wc -l plugins/sdlc/commands/init.md plugins/sdlc/commands/update.md plugins/sdlc/templates/CLAUDE.md plugins/sdlc/templates/AGENTS.md
```

The focused fixture suite reports PASS with no skips. ShellCheck reports no warnings.
The measured instruction lengths are 220, 211, 53 and 28 lines respectively. No CLAUDE.md,
Makefile or init/update sections were edited for these review fixes.

## Not verified

- No paid model calls, live init/update execution or production operations. `CI= make validate` passed (725 + 18 + 105).
- No approved GH-109 spec.md exists in this checkout; coverage is mapped to the review requirements rather than invented UC identifiers.
- The checker validates explicit Markdown destination syntax and fallback declarations; it cannot establish that arbitrary translated prose accurately describes fallback semantics.
