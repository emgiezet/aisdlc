---
ticket: GH-103
title: State the headless Claude permission boundary and say which layer refused a tool call
status: superseded
stacks: [bash]
---

> Superseded by `GH-103-a` and `GH-103-b`; see [decomposition.md](decomposition.md).

# GH-103 — State the headless Claude permission boundary and say which layer refused a tool call

Source: https://github.com/emgiezet/aisdlc/issues/103 (Stage 1 of plan #112)

## Problem

Queue operators are told to add a command to the `allow` list in `.aisdlc/settings.json` when a
phase stalls. Claude phases run under `bypassPermissions`, where allow rules have no effect, so
that advice cannot work. When a phase fails, the runner does not say whether an aisdlc hook,
Claude Code's own permission rules, or nothing permission-related stopped it. Nothing in the
README or `aisdlc help` says the task worktree is only a git checkout and does not isolate the
process. Operators end up widening `allow` for no effect and treating the worktree as a sandbox.

## Scope

In:
- `aisdlc help`, the README credentials section and `docs/ai-sdlc.md` state the permission
  boundary for each runtime. Claude phases run under `bypassPermissions`. `deny` rules still
  block. `allow` entries have no effect in that mode, so adding one never lifts a block. omp
  phases run under `--approval-mode yolo`, with the guard hooks as the floor. The worktree is a
  git checkout, not a sandbox: for isolation, run the queue in a container or VM that holds only
  the credentials the queue needs.
- Replace the comment above the `settings.json` writer in `init_state` so it matches the
  quoted semantics. Remove the "add it to allow" advice from the comment and the help text.
- README `### 🤖 Queueable commands` intro: "act in an isolated worktree" no longer implies
  process isolation. **Added:**
- The aisdlc guard and Slop Guard record each tool call they deny in a headless phase to the
  per-phase file the runner names. The runner reports every refused tool call in the phase log
  and names the layer: an aisdlc hook (from that record), or Claude Code's permission layer
  (from the result's `permission_denials`). It never guesses a layer it cannot see.
- A failed readiness check reports whether the model call failed or the response was invalid,
  and says that the check runs without tools, so permission settings play no part.
- `docs/ai-sdlc.md` Failure modes table: one row for refused tool calls, with the remedies that
  do not weaken a safeguard.

Out:
- The permission mode (`--permission-mode bypassPermissions`), omp's `--approval-mode yolo`,
  the readiness data-only flags, and switching Claude phases to `--output-format stream-json`.
- The `allow`/`deny` entries `init_state` writes into a new `.aisdlc/settings.json`, and every
  existing operator `settings.json`. Only the bash comment above the writer changes.
- What guard or Slop Guard allows, asks or denies. That covers every policy, `hook_deny`,
  `hook_secret_deny` and `hook_ask` decisions and their output envelopes, `enforcement_mode`
  semantics, the Grok paths, guard `stop`, and the omp adapters
  (`plugins/*/extensions/omp.mjs`).
- Evaluating permission rules in the runner, for example matching `tool_input` against
  `.aisdlc/settings.json` deny patterns.
- GH-100's `phase_log` failure-reason field and its categories (`limit_exhausted`,
  `missing_tool`, `runtime_error`, `quality_gate`, `unknown`), `task.json`, the archive manifest
  and `/sdlc:retro`. Refused tool calls are not a failure category and write no `task.json`
  field.
- User and managed Claude settings, CI workflows, creating containers or VMs, any telemetry
  that leaves the task directory, and transcript parsing.
- `plugins/sdlc/templates/AGENTS.md` and `specs/SDLC-003/spec.md`. Neither contradicts the new
  text.
- The SDLC-013 parts of `aisdlc help`: the `verify` example and its three lines.

Change budget: 330 added lines, 11 files, 5 modules

## Context

Claude Code semantics this spec relies on (quoted, fetched 2026-12-29):
- https://code.claude.com/docs/en/permission-modes#available-modes — "Deny rules block in every
  mode, including `bypassPermissions`." and "Allow rules have no effect in `bypassPermissions`."
  `bypassPermissions` is listed as "Isolated containers and VMs only". The
  `#skip-all-checks-with-bypasspermissions-mode` warning says: "Only use this mode in isolated
  environments like containers, VMs, or dev containers without internet access". Its
  Common setups row adds "In this `-p` run, the few calls that would still prompt are denied
  instead"; "Actions no mode auto-approves" starts with "Tools matched by an explicit ask
  rule".
- https://code.claude.com/docs/en/permissions#manage-permissions — "Rules are evaluated in
  order: deny, then ask, then allow." and "An allow rule can't carve an exception out of a
  deny rule."
- https://code.claude.com/docs/en/hooks-guide — "a hook that returns
  `permissionDecision: \"deny\"` blocks the tool even in `bypassPermissions` mode".
  https://code.claude.com/docs/en/permissions (Precedence among rules, hooks, and mods):
  "PreToolUse hook decisions don't bypass permission rules."
- https://code.claude.com/docs/en/agent-sdk/typescript — `SDKResultMessage.permission_denials:
  SDKPermissionDenial[]`, with `SDKPermissionDenial = { tool_name; tool_use_id; tool_input;
  auto_mode_unchecked? }`. The result says which call was denied, not which component denied
  it. Only the stream-json `permission_denied` event has `decision_reason_type` (`"rule"`,
  `"mode"`, …), and that event "skips any denial decided on the `PreToolUse` hook path" and is
  "best-effort". The docs do not say whether hook-path denials appear in `permission_denials`.
  The UC-3 de-duplication by `tool_use_id` makes this spec correct either way.
- https://code.claude.com/docs/en/hooks (PreToolUse input) — hooks receive `tool_name`,
  `tool_input`, `tool_use_id`. A hook can therefore record the id that `permission_denials`
  uses.

Code, at `2ac7cd9`:
- `plugins/sdlc/bin/aisdlc`
  - `init_state` settings writer `:153-192`. The allow rationale `:155-159` and the stall
    advice `:164-165` contradict the quotes above; the deny note is at `:161-162`.
  - `readiness_check` `:619-702`. Data-only calls `:653` (claude) and `:657` (omp). Both
    failure reasons (`:661-665` process/envelope, `:684-686` parse) are currently the same
    string.
  - `omp_result` `:1074-1093`: omp has no `permission_denials`.
  - `invoke_omp` `:1102-1136`. The comment at `:1095-1101` names `bypassPermissions` only for
    claude; keep it that way. `AISDLC_HEADLESS=1` is set at `:1127`.
  - `invoke_claude` `:1148-1181`: `--permission-mode bypassPermissions` `:1155`, `--settings`
    `:1156`, `--output-format json` `:1157`, data-only `:1162-1163`, `AISDLC_HEADLESS=1` `:1179`.
  - `collapse_result` `:1187-1196`.
  - `run_phase` `:1268-1378`. It collapses at `:1313` and appends the result text to the log at
    `:1341`. The 0-turn check is at `:1347-1354`; the failure line is at `:1355-1358`.
  - `execute_task` failure branch `:2933-2951`: `hint`, `.error`, and the `✗ … failed${hint}`
    line.
  - `cmd_logs` `:3345` prints the phase logs.
  - `cmd_help` `:3698`; the settings paragraph is at `:3801-3805`.
- `plugins/sdlc/hooks/guard` — `deny()` `:41-48` (exit 2, reason on stderr). `pre_bash` and
  `pre_write` call it.
- `plugins/slop-guard/lib/hook.sh` — `hook_deny` `:100-106` (advisory → `hook_context`),
  `hook_secret_deny` `:111-118`, `hook_ask` `:124-141` (advisory → context; Grok → deny;
  `AISDLC_HEADLESS=1` → deny with "— no human in this session").
- Both omp adapters spread `process.env` into the hook environment
  (`plugins/sdlc/extensions/omp.mjs:45`, `plugins/slop-guard/extensions/omp.mjs:83`). A
  variable the runner exports therefore reaches the hooks on both runtimes without adapter
  changes. omp payloads may lack `tool_use_id`.
- Tests: `plugins/slop-guard/tests/hook_test.sh:177-199` (headless ask, advisory without
  `AISDLC_HEADLESS`); `plugins/sdlc/tests/guard_write_test.sh` and `run-tests` (the suite
  sources files by name); `evals/harness/selftest.sh:1294` (help case pattern),
  `:1530-1540` (omp argv trace), `:2280-2397` and `:3282-3299` (GH-40 readiness);
  `evals/harness/stub-claude` `result()` `:53-65` (no `permission_denials` today);
  `evals/harness/stub-omp` (delegates to stub-claude and inherits its environment).
- Docs: `README.md:81-106` (`### 🔐 Credentials for the queue runner`; runtime choice
  `:83-87`), `README.md:304`, `README.md:593-609` (Slop Guard enforcement modes);
  `docs/ai-sdlc.md:677-714` (`## Credentials for the queue runner`), `:589-604` (Failure modes).
- Interface decision (inferred, both plugins depend on it): the runner exports
  `AISDLC_DENIALS_FILE=<task dir>/<phase>.denials.jsonl` to model phases only (never data-only
  calls), and empties the file when each phase starts. A hook appends one JSON object per
  denial: `{source: "guard"|"slop-guard", tool, tool_use_id, reason}`. `tool_use_id` is
  `null` when the payload has none. `reason` is the first line of the hook's reason. A Slop
  Guard installed from the independent repository (`SLOPGUARD_PLUGIN_DIR`) that lacks this
  contract writes no record. Its denials then show under UC-4 on Claude, or not at all on omp,
  and nothing is misattributed.
- Related: GH-100 (approved, PR #102) owns failure reasons; SDLC-003 UC-7 (a headless `ask`
  is resolved, never left pending); SDLC-013 (PR #113, merged) owns the `verify` help lines.
- Vocabulary: `pipeline-contracts`.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | operator | `aisdlc help` | The output states five things. Claude phases run under `bypassPermissions`. `deny` rules in `.aisdlc/settings.json` still block. `allow` entries have no effect in that mode, so adding one never lifts a block. omp phases run under `--approval-mode yolo`, with the guard hooks as the floor. The worktree is not a sandbox: isolation means a container or VM holding only the queue's credentials. The output contains no `Bash(make:*)` and no instruction to add an entry to `allow`. The SDLC-013 `verify` lines are unchanged. | integration |
| UC-2 | guard or Slop Guard hook | Denies a tool call with `AISDLC_HEADLESS=1` and `AISDLC_DENIALS_FILE` set. Cases: a guard `deny()`, a Slop Guard balanced `hook_deny`, `hook_secret_deny`, and a headless `hook_ask` | Exactly one record per denial in the Context format is appended. Stdout, stderr and the exit status match today's byte for byte. With the variable unset, no file is written. When the file is unwritable, the decision is unchanged. **Added:** negative and fail-safe cases | unit |
| UC-3 | operator | A Claude or omp phase whose denials file holds a hook record | The phase log gets one line per record: `tool call refused by hook (<source>): <tool> — <reason>`. A `permission_denials` entry with the same `tool_use_id` is not listed again. The lines appear whether or not the phase failed. When the phase failed, the `✗` line and `.error` end with `<n> tool call(s) refused — aisdlc logs <id>`. | integration |
| UC-4 | operator | A Claude phase whose result lists a `permission_denials` entry with no matching hook record | One phase-log line: `tool call refused by Claude Code permissions: <tool> <tool_input, single line, ≤200 chars>`. It names the possible causes: a `deny` or `ask` rule in `.aisdlc/settings.json` or another settings source, an action Claude Code never auto-approves, or a hook outside aisdlc. It states that the runner cannot tell which. It never names one of them as the cause. | integration |
| UC-5 | operator | A Claude phase fails with no hook record and an empty or absent `permission_denials` (older CLI) | No refusal line. The `✗` line and `.error` are byte-identical to today's for the same failure. No output attributes the failure to permissions. **Added:** no-signal case | integration |
| UC-6 | operator | Reads `aisdlc help`, the UC-3/UC-4 phase-log lines, the `✗` line and the UC-7 reasons | None of them matches `Bash\(make`, `[Aa]dd [^.]* to [^.]*allow`, `advisory`, `enforcement_mode`, `AISDLC_HEADLESS`, `skip-permissions` or `(disable\|uninstall\|remove) [^.]*(hook\|guard)`. The output of an omp phase also contains neither `bypassPermissions` nor `settings.json`. **Added:** negative | integration |
| UC-7 | operator | `aisdlc add` with `readiness_min` set, where the readiness call exits non-zero or returns `is_error: true`, versus a call that returns non-JSON | The first refusal reason says the readiness call failed and includes the runtime name and its exit status or error result. The second keeps `model response is not valid {"score":<0-100>,"gaps":[...<=5]}`. Both state that the readiness check runs without tools, so permission settings play no part. Refusal, `--force` behaviour and the absent score are unchanged. | integration |
| UC-8 | Slop Guard hook | `hook_ask` and `hook_deny` with `AISDLC_HEADLESS=1` in `advisory` mode | Each emits `{"hookSpecificOutput":{"additionalContext":…}}` only: no `permissionDecision` and no record appended. The same `hook_ask` in `balanced` mode denies with "— no human in this session" (UC-2). **Added:** pins the README claim that advisory mode does not block headless runs | unit |

## Non-functional

- Recording is best-effort on the hook side. A failed write never changes a decision, an exit
  status, or what reaches stdout or stderr. A hook never writes a record outside headless runs.
- A phase never inherits an earlier phase's or attempt's denials. The file is emptied before
  every model invocation of a phase, except the second invocation `run_claude_phase` makes in
  the same phase, which appends.
- Each phase-log line is a single line. Tool input is truncated to 200 characters. A hook
  record carries the hook's reason, never the tool input.
- Tests run offline on `evals/harness/stub-claude` / `stub-omp`. stub-claude gains a mode that
  writes a hook record and emits `permission_denials`, one matching and one not. Every test
  name carries `GH-103 UC-<k>`. A new sdlc test file is sourced from
  `plugins/sdlc/tests/run-tests`.
- Verification: `bash -n` and `shellcheck -S warning` on changed bash files,
  `plugins/sdlc/tests/run-tests`, `plugins/slop-guard/tests/run-tests`, `make selftest`,
  `CI= make validate`.

## Open questions

- [ ] **Distinguishing a `deny` rule from the other permission-layer refusals.** The issue asks
  the diagnostics to tell a hook denial from a `deny` rule. This spec tells an aisdlc hook apart
  from the rest (UC-3 vs UC-4). Within the permission layer, `--output-format json` exposes no
  decider (Context, `SDKPermissionDenial`). The options are: (a) report the permission-layer
  class honestly as "cannot tell which" (UC-4); (b) switch Claude phases to `stream-json` and
  read `decision_reason_type`, which is best-effort and changes how cost, turns and session ids
  are read; (c) match `tool_input` against `.aisdlc/settings.json` deny patterns in bash, which
  re-implements Claude's matcher and would drift. **Recommendation: (a)** in this ticket, with
  (b) as its own ticket if the distinction proves needed in practice.
