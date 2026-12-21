---
ticket: SDLC-013
title: The queue's verify gate is never configured — init and update do not write `verify`, and add queues tasks certain to fail
status: approved
stacks: [bash, instructions]
---

# SDLC-013 — The queue's verify gate is never configured

## Problem

Since v0.9.0 the queue runs a `verify` phase before ship, and `run_verify` treats an absent or
empty `"verify"` list in `.aisdlc/config.json` as FAIL. Neither `/sdlc:init` nor `/sdlc:update`
writes that key, and `aisdlc add` does not check for it. A maintainer who sets a repo up exactly
as documented and queues an approved spec pays for implement, qa and scope-check, then watches
every task fail at verify with "no verify commands configured".

## Scope

In:
- `aisdlc add` refuses a task whose phases include `verify` unless `.aisdlc/config.json` has
  a non-empty `verify` array of non-blank command strings. Name the key and file and tell the
  operator to set the list to the project's verification commands. Do not parse the Markdown
  profile in the runner or suggest a command that might not exist in this project.
- Apply the same rule to `--issue` and `pull` before a claim. A configuration refusal is not
  a lost claim: stop the pull without trying the next candidate. Keep `pull --dry-run` read-only.
- `/sdlc:init` writes `verify` into `.aisdlc/config.json`, derived from the profile it just wrote.
- `/sdlc:update` proposes `verify` when the key is absent, derived the same way; never rewrites a
  present value.
- `verify` documented in the `aisdlc help` example, the README queue section and the
  `docs/ai-sdlc.md` Queue configuration and Failure modes tables.
- `make sandbox` supplies the sandbox's own `make verify` command in local runner state.

Out:
- `run_verify` itself — its checks, report format and fail-closed semantics stay as they are.
- A run-time pre-check in `cmd_run`; tasks already queued without the key fail at verify as today.
- Changes to existing `--force` overrides for the spec and readiness gates.
- `.claude/sdlc.md` template fields — `verify` is derived from fields that already exist.
- Any change to phase order, `ALL_PHASES`, `ISSUE_PHASES` or `model_roles`.

Change budget: 130 added lines, 7 files, 5 modules

On 2026-12-21, @emgiezet approved this specification and the budget overrun for
PR #113, including the configuration writer and regression coverage. This exception
applies to this PR only; the original estimate and project limits remain unchanged.

## Context

- `plugins/sdlc/bin/aisdlc` — `run_verify` (reads `.verify // []`, FAIL when empty); `cmd_add`
  (spec gate via `check_spec`, `--phase/--phases`, `--no-pr`, `--issue`, `--force`; dies via
  `die`); `cmd_help` config example after "Write the config with /…:init, or by hand".
- [GitHub #104](https://github.com/emgiezet/aisdlc/issues/104) — scope and acceptance cases.
- `plugins/sdlc/commands/init.md` — Phase 3 config and Phase 4 handover. Already at 220 lines.
- `Makefile` — `sandbox` prints an `add --no-pr` example; this still includes `verify`.
- `plugins/sdlc/commands/update.md` — `## Phase 4: Runner config and directories`, the key list
  and the "Add absent keys / never rewrite a value" rules.
- `plugins/sdlc/templates/sdlc.md` — `## Stacks and verification`: the stacks table
  (Lint / format, Types / static, Tests) and `One command that runs everything`. The source
  `verify` is derived from.
- `docs/ai-sdlc.md` — `## Queue configuration` table (Setting | Config key | Env | Default | Notes).
- `evals/harness/selftest.sh` — fixtures already write `{"verify":[…]}` (`# verify fails closed
  without commands, so every fixture carries one that passes`); the existing `aisdlc help
  documents model_roles` case is the pattern for UC-5.
- Vocabulary: `pipeline-contracts` (the profile's glossary skill).

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | maintainer | `aisdlc add <TICKET>` with an approved spec and missing config, missing `verify`, `[]`, a non-array or a blank/non-string entry | non-zero exit; stderr identifies `.aisdlc/config.json`, `verify` and how to set it; queue and task records unchanged, no readiness call — test each variant | selftest |
| UC-2 | maintainer | same, config has `"verify": ["true"]` | task queued, as today | selftest |
| UC-3 | maintainer | UC-1 with `--force` or `--no-pr` | still refused; neither flag removes the verification requirement | selftest |
| UC-4 | maintainer | `aisdlc add <TICKET> --phases implement,qa` with no `verify` key | task queued with exactly those phases | selftest |
| UC-5 | maintainer | `aisdlc help` | output shows `verify` in the config example | selftest |
| UC-6 | maintainer | `/sdlc:init` on a repo whose profile sets `One command that runs everything` | `.aisdlc/config.json` has `"verify": ["<that command>"]` | live run (sandbox) |
| UC-7 | maintainer | `/sdlc:init` when that field is `none` | `verify` lists the stacks table's Lint, Types and Tests commands, row by row in that order, skipping `—`/`none` cells; no commands at all → `"verify": []` and the Phase 4 report says the queue will refuse tasks until it is set | live run (sandbox) |
| UC-8 | maintainer | `/sdlc:update` on a config without `verify` | the proposal lists `verify` with the UC-6/UC-7 derivation; a config that already has `verify` is left byte-identical in that key | live run (sandbox) |
| UC-9 | operator | `add --issue` or `pull` with two claimable issues and no `verify` | configuration refusal; neither issue changes; no lost-claim retry or queued task | selftest |
| UC-10 | operator | verification commands disappear after enqueue, or one exits non-zero | `verify` records FAIL and `ship` never starts | selftest |
| UC-11 | newcomer | follow the `make sandbox` example through `add --no-pr` | `make verify` configured outside the baseline commit; the example queues successfully | sandbox smoke |

## Non-functional

- Fail closed and early: the UC-1 refusal happens before any claim, worktree or model call.
- `init.md` stays ≤ 220 lines and `update.md` ≤ 220 (`make validate`).

## Open questions

None.
