---
ticket: GH-103-a
title: State the headless permission boundary in help, docs and the settings comment
status: approved
stacks: [bash]
---

# GH-103-a — State the headless permission boundary in help, docs and the settings comment

Source: https://github.com/emgiezet/aisdlc/issues/103

## Problem

Queue operators receive advice to widen `permissions.allow` when a phase stalls, without an explanation of the permission boundary of their selected runtime. The README calls the worktree isolated without distinguishing a git checkout from process isolation. Existing help does not tell operators where to inspect a refused tool call or distinguish it from a tool-free readiness failure.

## Scope

In:
- One observable outcome: an operator reading help or the queue documentation can identify the headless permission boundary and inspect existing evidence without weakening safeguards. This slice ships independently of GH-103-b.
- `aisdlc help`, README `### 🔐 Credentials for the queue runner`, and `docs/ai-sdlc.md` `## Credentials for the queue runner`: the literal boundary statements below, beside runtime/credential guidance. Help and the detailed guide also explain the three diagnostic cases using only existing artefacts.
- README `### 🤖 Queueable commands`: replace `isolated worktree` in the intro (`:304`) and in the `/sdlc:review` row (`:312`) with git-checkout wording. **Added:** prevents the adjacent section from contradicting the boundary.
- Only the comment above the `settings.json` writer in `init_state`: state (1) Claude phases use `--permission-mode bypassPermissions`, so their `allow` entries are inert and retained only to keep a complete permission set for a phase run by hand; (2) `deny` entries block in every mode and form a floor beneath the guard hooks; (3) nothing in this file lifts a hook's or a `deny` rule's refusal. Remove the stall/add advice and the claim that a throwaway worktree bounds granted permissions. **Added:** retaining the existing allow entries for manual runs is an explanatory decision, not a settings change.
- Readiness refusal wording distinguishes a failed model call from an invalid response and explains that this check has no tools. Existing refusal and force semantics stay intact.
- Offline acceptance assertions in the existing runner selftest and hook tests; the only new advisory scenario is advisory combined with `AISDLC_HEADLESS=1`.

Out:
- **GH-103-b**: hook denial records, their file/environment contract, phase-log attribution, `permission_denials` reporting, refusal counts, and the unresolved distinction between a deny rule and other permission refusals. This slice adds no runtime denial recording, parsing, or attribution.
- Changing Claude's permission mode, omp's approval mode, data-only flags, output formats, or any `allow`/`deny` entry written to `.aisdlc/settings.json`. Only the writer's comment changes; existing settings files are untouched.
- Guard and Slop Guard decisions, policies, output envelopes, enforcement modes, secret handling, Stop decisions, Grok behavior, or either omp adapter.
- GH-100's `phase_log` failure reasons and categories, `task.json`, the archive manifest, and retro. Documenting existing `sessions[].transcript` is not a schema or persistence change.
- SDLC-013's `verify` help example and its three help lines.
- User or managed settings, CI, provisioning containers or VMs, telemetry, transcript parsing, new stub capabilities, and unrelated documentation or refactoring.

Change budget: 160 added lines, 5 files, 5 modules

## Context

References below were checked against main `2ac7cd9`; they are not the issue's older line numbers. Read-only evidence paths do not expand the five-file change surface.

- `plugins/sdlc/bin/aisdlc:153-192`: settings comment and unchanged JSON writer; `:3801-3805`: current misleading settings/help paragraph.
- `plugins/sdlc/bin/aisdlc:619-702`: `readiness_check`; `:653-657`: runtime calls with data-only enabled; `:661-665` and `:684-687`: currently indistinguishable failure reasons.
- `plugins/sdlc/bin/aisdlc:1102-1127`: omp approval mode, data-only flags and headless invocation; `:1148-1179`: Claude permission mode, settings, JSON output, data-only flags and headless invocation. `:1074-1093`: normalized omp results have no `permission_denials` field.
- `plugins/sdlc/bin/aisdlc:1268-1271`: `<phase>.log` and `<phase>.json`; `:1313-1325`: collapse result and append `sessions[]` with a transcript path or null; `:1341`: append only the model's `.result` text, not the full session transcript, to the phase log.
- `plugins/sdlc/hooks/guard:41-48`: refusal reason on stderr and exit 2 for Claude; `plugins/slop-guard/lib/hook.sh:100-141`: policy/secret refusal envelopes and the headless ask suffix. These show what hooks emit, not a guarantee of how every CLI version persists it.
- `evals/harness/stub-claude:53-65`: result envelope without `permission_denials`; `:122-134`: existing `READINESS_FAIL_EXIT` and `READINESS_ERROR_ENVELOPE` knobs. `evals/harness/stub-omp` delegates to this stub and creates only a placeholder session JSONL. Neither stub proves real transcript contents or denial-field presence; do not extend them to pretend otherwise.
- `evals/harness/selftest.sh:1294-1307`: rendered-help assertion pattern; `:2380-2389`: readiness failure knobs already exercised, asserting status and queue emptiness only, not reason wording; `:3228-3231`: README assertion precedent; `:3282-3293`: existing data-only assertions. UC-7 therefore needs message assertions but no stub change or replacement of a message-pinning assertion.
- `plugins/slop-guard/tests/hook_test.sh:177-199`: balanced headless ask and non-headless advisory cases already exist. UC-8 adds only the missing combined environment.
- `README.md:81-106`: credentials/runtime guidance; `:302-305`: queue introduction; `:312`: `/sdlc:review` row in the same Queueable commands section, also using `isolated worktree`; `:593-602`: existing enforcement-mode documentation (not a remedy for a refusal).
- `docs/ai-sdlc.md:589-604`: Failure modes table; `:677-714`: runtime/credentials section.
- **Added:** Estimate basis for the `Change budget:` line: ~45 lines in `plugins/sdlc/bin/aisdlc` (help paragraph, `init_state` comment, readiness reasons), ~45 across `README.md` and `docs/ai-sdlc.md`, ~60 in `evals/harness/selftest.sh`, ~10 in `plugins/slop-guard/tests/hook_test.sh`. Modules by `_size_stats`' first-two-segment rule (`plugins/sdlc/bin/aisdlc:1510-1511`): `plugins/sdlc`, `plugins/slop-guard`, `evals/harness`, `README.md`, `docs/ai-sdlc.md`. Comparators (`git show --numstat`, specs excluded): `eaa5904` 169 lines / 5 files; `8622492` 142 / 9; `82ddfaa` 617 / 10 — each carried new runtime behaviour this slice does not, so 160 is the upper end of the 120–160 review estimate.

Quoted Claude Code sources, independently verified in the review on 2026-12-29 (source-document line numbers, not repository lines):
- [Permission modes](https://code.claude.com/docs/en/permission-modes#available-modes), line 38: "Deny rules block in every mode, including `bypassPermissions`." and "Allow rules have no effect in `bypassPermissions`." Line 32 labels its use "Isolated containers and VMs only"; line 759 warns "Only use this mode in isolated environments like containers, VMs, or dev containers without internet access". Line 74: "In this `-p` run, the few calls that would still prompt are denied instead"; lines 40–43 include "Tools matched by an explicit ask rule" among "Actions no mode auto-approves".
- [Permissions](https://code.claude.com/docs/en/permissions#manage-permissions), lines 64–66: "Rules are evaluated in order: deny, then ask, then allow." and "An allow rule can't carve an exception out of a deny rule." Line 711: "PreToolUse hook decisions don't bypass permission rules."
- [Hooks guide](https://code.claude.com/docs/en/hooks-guide), line 1000: "a hook that returns `permissionDecision: \"deny\"` blocks the tool even in `bypassPermissions` mode".
- [TypeScript SDK result reference](https://code.claude.com/docs/en/agent-sdk/typescript): `"permission_denials: SDKPermissionDenial[]"`, with `"tool_name"`, `"tool_use_id"`, and `"tool_input"` in the denial shape. The review verifies that the docs do not specify whether hook-path denials appear there. A listed call is not proof of a particular deciding layer; neither an absent field nor an empty list proves no hook refusal occurred.

**Added:** diagnostic wording below deliberately promises inspection of available evidence, not guaranteed transcript contents or automatic layer identification. Code stores a path or null, while the stubs do not capture real hook tool results. Minimizing credentials and keeping the safeguards enabled are operator recommendations, not new runtime guarantees.

### Literal boundary and diagnostic text contract

UC-1 and UC-9 use these same literal sentences (contiguous within each sentence; Markdown styling may surround a sentence but must not interrupt it):

- `Claude phases run under bypassPermissions.`
- `deny rules still block.`
- `allow entries have no effect in that mode.`
- `omp phases run under --approval-mode yolo.`
- `Guard hooks remain the floor.`
- `the worktree is a git checkout, not a sandbox.`

Accompanying text explicitly ties the deny/allow statements to Claude and `.aisdlc/settings.json`, says adding an allow entry cannot lift a refusal, and recommends an isolated container or VM with only the credentials the queue needs for Claude. The omp sentence never names `bypassPermissions`.

Help's diagnostic paragraph and the detailed guide's Failure modes entry must explain all three cases, with the Claude claims supported by the quoted sources above. The Failure modes Symptom cell reads `A phase's tool call was refused`.

1. Hook: inspect the session transcript, when available, at `task.json` `sessions[].transcript`, rather than treating `<phase>.log` as the complete tool history. Look for the hook's own emitted reason: `guard: …` for the aisdlc guard, or Slop Guard policy text; a balanced headless ask includes `— no human in this session`. Say these are reasons to look for in recorded tool results, not guaranteed records or a new runner diagnostic.
2. Claude permission rule: a deny rule still blocks and an ask rule is denied in a `-p` run (permission-modes quotes). Inspect the available transcript's Claude permission message and the refused call under `permission_denials` in `<phase>.json` **when the CLI emits that field** (SDK result reference). Neither the runner nor that list alone identifies a deny rule versus another refusal; hook-path inclusion is unspecified. Adding allow entries cannot override a deny rule, and a hook cannot override permission rules (permissions quotes). Do not promise this field for omp.
3. Readiness: Claude uses `--tools ""` (also isolated MCP configuration), omp uses `--no-tools --no-extensions`; no tool call occurs. A failed readiness call or invalid response is not a tool-permission refusal (UC-7); do not suggest changing permissions to fix it.

Remedies retain safeguards: fix the refused operation or an invalid spec/response as appropriate, inspect the recorded reason, and keep hooks and their policies enabled. Adding allow entries, switching to advisory enforcement, or removing hooks are not remedies. In the actual help/Failure modes copy, express the latter two as positive safeguard-retention guidance, without the forbidden tokens/patterns in UC-6a; no mention of advisory configuration is needed.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | operator | Runs `aisdlc help` | Rendered output contains every literal boundary sentence above and the accompanying isolation/credential guidance. Its diagnostic paragraph covers the three existing-evidence cases, conditional transcript/denial availability, and safe remedies in the text contract. The omp sentence names `--approval-mode yolo`, not `bypassPermissions`. SDLC-013's `verify` example and three lines are unchanged. | integration |
| UC-6a | operator | Reads rendered help, the `init_state` settings-writer comment (the `#` lines between `# Permissions handed to every headless run.` and `if [ ! -f "$dir/settings.json" ]`, `#` stripped), and each UC-7 refusal reason, each with newlines folded to single spaces before matching (today the stall advice spans `aisdlc:3804-3805` and `:164-165`, so an unfolded line grep passes against the current text) | None matches `Bash\(make`, `stalls[^.]*add it`, `advisory`, `enforcement_mode`, `AISDLC_HEADLESS`, `skip-permissions`, or `(disable\|uninstall\|remove) [^.]*(hook\|guard)` (ERE; `\|` here only escapes the table delimiter — the test uses the unescaped pipe character for alternation). The omp help sentence contains no `bypassPermissions`. The comment states all three Scope points, not a worktree-as-security rationale. **Added:** negative checks; UC-6 is split without renumbering its retained scope. | integration |
| UC-7 | operator | Adds a spec with `readiness_min` configured, with a nonzero model exit, an error envelope, or an invalid response | Nonzero exit reports a failed readiness call, runtime name and exit status; a zero-exit error envelope reports a failed readiness call, runtime name and `is_error: true`. Invalid response retains `model response is not valid {"score":<0-100>,"gaps":[...<=5]}`. All three reasons state that readiness runs without tools, so permission settings play no part. Refusal status, empty queue, absent score, and existing `--force` behavior stay unchanged. Exercise both supported runtimes with the existing stubs. | integration |
| UC-8 | Slop Guard hook | Calls `hook_ask` and `hook_deny` with both `AISDLC_HEADLESS=1` and advisory enforcement | Each emits only `{"hookSpecificOutput":{"additionalContext":…}}`, preserving its original reason and with no `permissionDecision`. **Added:** this combined environment is the only new coverage; retain, rather than duplicate, existing balanced-headless and ordinary advisory cases. No hook behavior changes. | unit |
| UC-9 | operator | Reads README credentials/runtime guidance and the whole `### 🤖 Queueable commands` section through its command table, and the detailed guide's credentials and Failure modes sections | Each credentials section contains the same literal boundary sentences as UC-1 and the accompanying isolation/credential guidance. The `### 🤖 Queueable commands` section (through its command table) no longer contains `isolated worktree`. The Failure modes table gains a row whose Symptom cell contains both `tool call` and `refused` (no row on main does; `docs/ai-sdlc.md:602` carries `refused` alone, so the assertion must match both tokens inside one `\| … \|` cell); its literal Symptom text is `A phase's tool call was refused`. Its explanation covers all three diagnostic cases in the text contract, points to the existing transcript path and conditional Claude `permission_denials`, and makes no guaranteed attribution. Its Fix retains safeguards, recommends no allow entry, and contains none of the unsafe-advice patterns from UC-6a. **Added:** documentation assertions close the original draft's uncovered surfaces. | integration |

## Non-functional

- Use offline tests only, with existing stubs; no real models, network calls, new denial fixtures, or claims that stub output verifies third-party transcript persistence.
- Every acceptance test name includes `GH-103 UC-<k>`, including `GH-103 UC-6a`. Assert rendered help and the named documentation/comment surfaces, plus observable readiness refusal output; no copying the implementation into tests. Preserve existing non-message readiness and hook assertions.
- Do not change runtime invocation arguments, settings contents, result handling, session recording, hooks, adapters, or failure classification to make the prose true. Documentation must preserve the evidence limitations above.

## Open questions

None. The deny-rule-attribution decision belongs to GH-103-b; this slice documents the limits of existing evidence without selecting or implementing an attribution mechanism.
