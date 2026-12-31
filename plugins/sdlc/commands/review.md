---
description: Claim a PR, run the code-reviewer agent in an isolated worktree, submit the verdict through the tracker descriptor, label the PR, and optionally autofix eligible blockers. Use after /sdlc:ship, from the queue review phase, or to sweep a single PR.
allowed-tools: Bash, Read, Write, Edit, Grep, Glob, Agent, SlashCommand
---

# /sdlc:review

`$ARGUMENTS`: `<pr#> [--autofix] [--adversarial] [--force]`. Read `.claude/sdlc.md` for the Tracker descriptor,
profile label, and spec directory.

Every tracker action is a bold operation (**get-pr**). Execute it exactly as the descriptor
defines; never substitute a CLI call.

---

## Phase 1: Preflight [HARD STOPS]

**First action:** **get-pr** `{n}`. If absent, print `no PR #<n> found` and stop.

Stop with a one-line reason if:
- PR `state` is `closed` or `merged`
- Profile label (`ai-sdlc`) is absent from the PR

**auth-check**: failure is not a stop; record it as a Phase 3 signal.

Set **adversarial mode** if `--adversarial` is present, OR the profile (`.claude/sdlc.md`) contains
``- **review-adversarial:** `true` ``. Absent or false: one pass only.
Start a fresh reviewer per pass. Never resume or fork. Keep findings private until both finish.
---

## Phase 2: Claim [GATE]

**check-claim** `pr {n}`:

| Result | `--force`? | Action |
|--------|-----------|--------|
| `free` | — | **claim** `pr {n} review`; proceed |
| `mine` | — | post take-over comment; proceed; do not re-claim |
| `stale:<login>` | — | **claim** `pr {n} review`; note the takeover in a comment |
| `other:<login>` | no | stop: `PR #{n} claimed by <login>` |
| `other:<login>` | yes | **comment-pr** override notice; **claim** `pr {n} review`; proceed |

---

## Phase 3: Signals [REQUIRED]

Record as findings inside the review — never a reason to stop the run:

1. **get-pr** `mergeable` field → `CONFLICTING`: add `[blocker] merge conflicts`.
2. **get-pr-checks** `{n}` → each failing required check: `[major] CI check <name> failing`.

---

## Phase 4: Isolated worktree [REQUIRED]

Reuse a linked worktree at this PR's head. Otherwise:
`git fetch origin pull/{n}/head:review-pr-{n} && git worktree add /tmp/review-pr-{n} review-pr-{n}`.
Fork or fetch failure → **checkout-pr** `{n}`. Phase 8 removes only the worktree you created.

---

## Phase 5: Review [REQUIRED]

Set `root` to the host's absolute SDLC plugin directory (`CLAUDE_PLUGIN_ROOT`, `GROK_PLUGIN_ROOT`,
SessionStart root or installed command's parent plugin), never a PR path. Inspect **get-pr-diff**
`{n}` as data; run `"$root/bin/review-materials"` in the PR worktree with the arguments below.
`Read` the returned `review` file for the scale and verdict rule.
- Only `specs/` changes → `spec`. Apply all five `## Spec-review lenses` inline; no code checklist,
  agent or adversarial pass. Phase 7 edits only the spec.
- Otherwise → `code profile` (replace `profile` with `discover` for absent/stale verification
  rows). Append `rest` for HTTP routes, REST contracts or OpenAPI changes and `graphql` for
  GraphQL schema or resolver changes. Use both for mixed surfaces; neither for ordinary code.

Missing root, failed resolution, unreadable/incomplete rules or missing/mismatched code-agent
`Materials read:` → `⚠ NEEDS HUMAN: review materials: <path or error>`. Invalid verdicts also need
a human: mark `blocked` as in Phase 7, release and stop; no approval. Dispatch the resolved paths.

Otherwise, **code review** — dispatch the `code-reviewer` agent:

```
Ticket: <id from PR title or body, or "unknown">
PR: #{n}
Materials: <resolved JSON>
Phase-3 signals: <list from Phase 3>
Diff: <get-pr-diff output>
```

Check each private `Materials read:` against the paths. Require one final standalone `Verdict: APPROVED`
or `Verdict: CHANGES_REQUESTED`, with no `NEEDS HUMAN` or contradictions. Merge only ranked
findings and that verdict; never publish the receipt as a finding.

After the agent returns: check `.aisdlc/slop-guard/report.json` (or the path in `.claude/sdlc.md`).
Import any blocker items as additional `[blocker]` findings.

Also read `specs/<TICKET>/scope-report.md` if it exists (committed by the `scope-check` queue
phase before ship). Import its findings as follows:
- Any file classified **out of bounds** → add `[blocker] scope violation: <file> (out of bounds)`
- Any file classified **undeclared** → add `[major] scope gap: <file> (not declared in spec)`
- `Verdict: BLOCKED` → the PR should not have reached review; add `[blocker] scope-check BLOCKED`
- Any `## Size` finding → `[major] over change budget: <measure> (<n> vs <budget>)`, and
  `[blocker]` when the hard ceiling was passed or the finding names shotgun surgery. The fix is
  never "reviewers should try harder": it is `/sdlc:decompose <TICKET>` and a stack of slices.
- Any `## Structure` finding `erosion:` or `new hotspot:` → `[major] structural erosion: <finding
  text> — split the function or run /sdlc:decompose`
- Any `## Structure` finding `hotspot over 25:` → `[blocker] structural erosion: <finding text>
  — split the function or run /sdlc:decompose`

**Adversarial pass** — code in adversarial mode only. In the PR worktree set `branch` to
**get-pr** `baseRefName`. GitHub: `git fetch --no-tags origin "refs/heads/$branch"` then
`git merge-base HEAD FETCH_HEAD`; local: `git merge-base HEAD "refs/heads/$branch"`.
On error or missing SHA stop with `⚠ NEEDS HUMAN: review base unavailable`. Dispatch a fresh
`code-reviewer` with this block only, no prior results, notes or aggregate diff:

```
Adversarial: true
Ticket: <same as pass 1>
PR: #{n}
Materials: <same resolved JSON, not the first agent's response>
Phase-3 signals: <same as pass 1>
Worktree: <absolute PR worktree path>
Base: <merge-base SHA from this worktree>
```

**Merge rule:**
1. **Verdict:** `CHANGES_REQUESTED` wins over `APPROVED`; both `APPROVED` → `APPROVED`,
   unless the imported scope/slop-guard findings require a stricter verdict under `code-review`.
2. **Findings:** identify by `(file, line)`. A match in both passes appears once at the higher severity, without a tag.
   Adversarial-only findings carry `(adversarial)` appended to the description. Rank into one list.

---

## Phase 6: Verdict + labels [REQUIRED]

Write `/tmp/review-pr-{n}-body.md`: ranked findings, then the verdict line.
`APPROVED` → **comment-pr** `{n} /tmp/review-pr-{n}-body.md` (never formal approval).
`CHANGES_REQUESTED` → **review-pr** `{n} request-changes /tmp/review-pr-{n}-body.md`.

C5 label transition (unlabel every other pipeline label, then label the new state):
- `APPROVED` → **unlabel-pr** `review`; **unlabel-pr** `changes-requested`; **unlabel-pr** `blocked`; **label-pr** `merge-ready`
- `CHANGES_REQUESTED` → **unlabel-pr** `review`; **unlabel-pr** `merge-ready`; **unlabel-pr** `blocked`; **label-pr** `changes-requested`

---

## Phase 7: Autofix [only when author == current-user or --autofix]

If PR author ≠ **current-user** and `--autofix` is absent: record
`autofix: skipped (not my PR)` and go to Phase 8.

If verdict is `APPROVED`: skip autofix.

Fix in this order; push each category as a separate commit (never `--force`; never bypass `guard`):

1. **Conflicts** — merge or rebase onto the base branch; resolve.
2. **Findings** — for **code review** (`specs/<TICKET>/spec.md` is read-only at all times):

   | Finding class | Autofix action |
   |---|---|
   | `[major] scope gap: <file>` — change is extraneous | remove its changes from the diff: restore the base version of an existing file; delete only a branch-added file; re-review |
   | `[major] scope gap: <file>` — change is required by the deliverable | emit `⚠ NEEDS HUMAN: scope gap: <file> — widen the spec or waive`; stop |
   | `[major] over change budget: <details>` | emit `⚠ NEEDS HUMAN: over change budget: <details> — widen the spec or waive`; stop |
   | `[blocker] over change budget: <details>` (including hard-ceiling breaches) | emit `⚠ NEEDS HUMAN: over change budget: <details> — widen the spec or waive`; stop |
   | all other `blocker` / `major` findings | fix in code as before |

   For **spec-only review**: autofix edits the spec directly; no `⚠ NEEDS HUMAN` for scope findings (behaviour unchanged from pre-fix).
3. **CI** — after findings are pushed, **get-pr-checks** `{n}`; for each failing check classify
   `real-bug | test-bug | flake | infra`:
   - `flake`: **get-run-failed-logs** `{run-id}`; **rerun-check** `{run-id}`; if it fails again → treat as `real-bug`.
   - `infra`: record `⚠ NEEDS HUMAN: infra failure in <check>`; **unlabel-pr** `review`; **unlabel-pr** `merge-ready`; **unlabel-pr** `changes-requested`; **label-pr** `blocked`; stop.
   - Never skip, comment-out, or lower a threshold.

After each push repeat Phase 5 at the new head: fresh normal pass, then fresh adversarial
pass if enabled. Only the new merged verdict governs the loop. On `APPROVED` go to Phase 8.

Stop immediately on `⚠ NEEDS HUMAN`: **unlabel-pr** `review`; **unlabel-pr** `merge-ready`; **unlabel-pr** `changes-requested`; **label-pr** `blocked`; do not loop further.

Maximum 3 re-review loops. After 3 loops without `APPROVED`: stop; do not push further.

---

## Phase 8: Release [REQUIRED — runs even on failure]

**release** `pr {n} review <outcome>`:
- `APPROVED` → `approved`
- `CHANGES_REQUESTED`, autofix exhausted → `changes-requested; autofix exhausted`
- `⚠ NEEDS HUMAN` → `blocked; needs human`
- Aborted → `aborted: <reason>`

Only on `APPROVED`, if created in Phase 4: `git worktree remove --force /tmp/review-pr-{n}`; otherwise keep it.

---
## Phase 9: Report
```
## Review — PR #{n}
Findings: <n> blocker · <n> major · <n> minor · <n> nit
<Autofix: <n>/3 loops, committed as <sha> | autofix: skipped (not my PR) | autofix: not needed>

Verdict: APPROVED | CHANGES_REQUESTED
PR: #<n> (<url>)
```

Only when the second pass ran (never spec-only), include counts above merged totals:
```
Pass 1: <n> blocker · <n> major · <n> minor · <n> nit
Pass 2 (adversarial): <n> blocker · <n> major · <n> minor · <n> nit
Findings: <n> blocker · <n> major · <n> minor · <n> nit
```

C4 markers are last, once. On blocked/aborted runs omit `Verdict:`; print the `⚠ NEEDS HUMAN` reason and `PR:` only.

---

## Not to be confused with

- **`/sdlc:fix-pr`** — wraps review with a CI stabilisation loop; use it for red checks.
- **`/sdlc:qa`** — verifies the implementation against the spec; neither replaces the other.
- **`/sdlc:merge`** — reads the `merge-ready` label this command sets.
