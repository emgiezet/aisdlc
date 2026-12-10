---
ticket: GH-100
title: "Report why terminal queue phases failed in retro"
status: approved
stacks: [bash, instructions]
---

# GH-100 — Diagnose failed queue phases in retro

Source: https://github.com/emgiezet/aisdlc/issues/100

## Problem

Queue operators have to open task logs to distinguish an exhausted limit, an unavailable tool and a runtime failure. `/sdlc:retro` groups most of these failures together, so its counts do not tell operators whether to fix the environment, split the task or investigate the runner.

## Scope

In:
- Write an attempt number and a controlled failure reason into new `task.json.phase_log[]` entries; retain those fields in the existing archive copy and `manifest.phases` projection.
- Add a deterministic failure breakdown to `/sdlc:retro`, over its existing selected live or deduplicated archived task set. Test the same aggregation used by the command on both input modes.

Out:
- New telemetry channel, archive backfill, raw log or transcript analysis, changes to spend caps, proactive warnings, retry behavior or tracker mutations.
- Changing task and phase verdicts, existing report metrics, review policies or `/sdlc:retro` issue handoff. Closed-PR learning work in GH-88 and eval changes in GH-98 are independent.

Change budget: 290 added lines, 6 files, 2 modules

## Context

- `plugins/sdlc/bin/aisdlc`: `run_phase`, `invoke_claude`, `invoke_omp`, `omp_result`, `execute_task` and `_ph_log`, `cmd_retry`, `archive_task`. `execute_task` increments `.attempts`; retries retain earlier `phase_log` rows.
- `plugins/sdlc/commands/retro.md`: Phase 0 archive selection/deduplication, Phase 1 live selection, Phases 2–4 report. Use the already-selected task records, not transcripts. If a separate deterministic query is used, it lives in `plugins/sdlc/lib/retro-failures.jq` and is shared by the command and offline tests.
- `evals/harness/selftest.sh`, `evals/harness/stub-claude`, `evals/harness/stub-omp`: offline phase-result and archive fixtures.
- Category contract: `limit_exhausted` = a supported runtime explicitly reports an enforced limit was reached; `missing_tool` = the runner confirms a required executable or plugin is unavailable; `runtime_error` = a trusted structured runtime failure not covered by either more specific category; `quality_gate` = the pipeline stops on a confirmed verification, scope or quality verdict; `unknown` = no trusted positive classification. Do not assign a category from model text, a zero-turn result, or a generic nonzero exit alone. The extra `quality_gate` value separates an expected negative gate from a broken runtime.
- A failure belongs to the last unsuccessful terminal phase of the current attempt, not the last failure across all attempts. A legacy single-attempt record may retain a phase if its last row is terminal and unsuccessful; the missing reason is still `unknown`. If the current attempt has no attributable phase, group it under phase `unknown` and reason `unknown`. The attempt rule and compatibility fallback are inferred guards against attributing stale errors to retries.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | queue operator | Run a phase with an explicit structured result that an actually enforced cap was reached | Its terminal `phase_log` row stores `limit_exhausted` and the current attempt. The equivalent subscription or OMP case without that cap is never labeled `limit_exhausted`. | integration |
| UC-2 | queue operator | Run a phase where the runner confirms a required tool or guard plugin is unavailable | The failed phase stores `missing_tool`; the existing stop remains in force and no later phase runs. | integration |
| UC-3 | queue operator | Run a phase with a structured runtime error, or with only generic failure data or misleading model text | The structured case stores `runtime_error`; cases without a reliable cause store `unknown`. The new reason field never contains raw result text. | integration |
| UC-4 | queue operator | Run a task stopped by a deterministic `verify` failure or terminal scope verdict; run another task with a nonterminal scope warning | Actual stops are recorded as `quality_gate` in their terminal phase. A warning that does not stop the task does not enter the failure breakdown. | integration |
| UC-5 | retro operator | Report across live and archived copies of a filtered task set containing failed, successful and legacy tasks | Each mode reports the same `phase × reason × count` for equivalent inputs; exactly one count per selected failed task, no counts for successful tasks, and missing or unrecognized historical reasons counted as `unknown`. Existing metrics and issue-handoff behavior remain unchanged. | integration |
| UC-6 | retro operator | Report archived retries or a task whose newest attempt failed before recording any phase | Archive deduplication retains the highest attempt with existing tie-breaking. The failure breakdown never attributes a previous attempt's reason to a later attempt; use `unknown` phase and reason when no current phase can be attributed. | integration |

## Non-functional

- `phase_log` remains append-only and best-effort. The new reason is an allow-listed scalar, with no raw messages or secrets. Adding or failing to add the diagnostic must not affect phase execution or task status.
- Use stable report ordering and one summary line per phase; retain the command and report length budgets. `--archive` never reads live task state, and live mode never reads the archive.
- Verify with offline stubs for both runtimes, `make selftest`, `bash -n` for changed shell scripts, and the instruction budget checks. No paid calls or tracker operations are needed to exercise the added breakdown.

## Open questions

None.
