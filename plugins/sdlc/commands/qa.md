---
description: Independently verify an implementation against its spec and close the test gaps — runs the auto-qa agent to build a UC×test coverage matrix, closes the gaps it finds, and writes specs/<TICKET>/qa-report.md with a PASS/GAPS verdict. Use after /sdlc:implement, before opening a PR or reviewing agent-written code.
allowed-tools: Bash, Read, Write, Edit, Grep, Glob, Agent
---

# /sdlc:qa

The step that decides whether a human should spend attention on this branch. It runs before
anyone reads the code, and its verdict is what they read first.

`$ARGUMENTS` is the ticket id. Read `.claude/sdlc.md` for the specs directory and the
verification commands; paths below assume the default `specs/`.

**First action, before anything else:** check that `specs/<TICKET>/spec.md` exists. If it does not,
print `no spec at specs/<TICKET>/spec.md — nothing to verify against` and stop. Do not search the
repository, do not look for the ticket elsewhere, do not reconstruct the requirements from the
diff. Verifying code against itself is worthless, and a missing file is an answer that must cost
one tool call.

Also requires a branch carrying the implementation (typically `ai/<TICKET>-<slug>`). If the diff
against the base ref is empty, say so and stop — there is nothing to verify yet.

---

## Phase 1: Independent verification

Resolve the matrix in the target worktree with `"$root/bin/review-materials" qa profile`.
Use `qa discover` instead if the profile's verification rows are missing or stale. `$root`
is the host's absolute SDLC plugin directory (`CLAUDE_PLUGIN_ROOT`, `GROK_PLUGIN_ROOT`,
SessionStart root or installed command's parent plugin), never a path discovered in the worktree.
Use the returned absolute `matrix` path in both modes. If resolution or reading fails,
record the exact error under **Not verified** as blocking `GAPS`, never infer a pass.

**Subagent mode:** dispatch `auto-qa` with ticket id, spec path, diff base and
`Matrix: <absolute matrix path>`. Do not pre-digest the implementation for it.

**Inline mode:** follow the `auto-qa` agent's order of work yourself — spec first, then diff,
then tests, then read `matrix` and run the checks, then hand-verify uncovered UCs. The order is the
method; reading the implementation first makes you agree with it.

Either way the output is a UC×test matrix, real suite output, and a findings list.

**Runtime pass.** Read `Verification map:` from `.claude/sdlc.md`. When it is a path, the UCs
whose observable result is runtime behaviour are driven through the map's **Drive** recipe —
launch, doctor, drive, evidence into `specs/<TICKET>/qa/`, cleanup — instead of improvising a
way in. A UC the map cannot reach is a finding naming the missing recipe, not a UC quietly
dropped to "checked by hand"; run `/sdlc:verify-map` to close it. When it is `none`, the runtime
check is improvised as before and the report says `verification map: none` in one line.

---

## Phase 2: Close the gaps

For every gap the matrix shows — a UC with no test, or a test asserting something weaker than
its UC:

- **Subagent mode:** dispatch a test-writing subagent per gap, with the specific use-case row,
  its required observable result, and the file where the sibling tests live. One dispatch per gap
  keeps each context small and the tests focused.
- **Inline mode:** write the tests yourself, following `dense-testing`.

Rules for this phase:

- New tests carry their `UC-<n>` id in the name.
- A new test that fails is a **finding, not a task**: it means the implementation does not
  satisfy that UC. Do not fix the implementation here — record it and let the verdict be
  `GAPS`. Silently repairing the code is how a QA step stops being a check.
- Do not weaken an existing test to reconcile it with the code. A test contradicting the spec
  goes in the findings with both sides quoted.
- Scope creep found in the diff stays in the findings. Do not delete someone else's code as
  part of QA.

Then re-run the affected suites and refresh the matrix with the real numbers.

---

## Phase 3: Report

Write `specs/<TICKET>/qa-report.md` in the `auto-qa` format. Its first two lines are exactly:

```markdown
# QA report — <TICKET>
Verdict: PASS
```

or `Verdict: GAPS (<n> findings, <n> blocking)` on the second line. Write the verdict line
plain, starting with `Verdict:` — no bold, no bare `PASS`: `/sdlc:merge` gate 4 and
`/sdlc:retro` read the verdict from a line starting `Verdict:` (`pipeline-contracts`).
Then: UC coverage table, exact suite output with skip counts, per-tier counts of new tests,
numbered findings with file and line, and an explicit "Not verified" section.

Verdict rules:

- **PASS** — every UC has a passing test carrying its id, zero skips, no blocking finding.
- **GAPS** — anything else. A UC verified only by hand is `GAPS`: unattended work needs a
  regression net, not a one-time observation.
- **Shape is a finding, never a verdict override.** Record
  `Tiers (new tests): unit <n> / integration <n> / e2e <n>`. New unit tests not outnumbering new
  integration + e2e tests, with no reason given, is a `major` finding; an e2e case asserting a
  rule a unit test already pins is `minor`.

Never round up to PASS. The queue's value depends on this verdict being trustworthy: a human
who learns that PASS sometimes means "nearly" has to read every diff again, and the whole
pipeline collapses back to manual review.

---

## Phase 4: Commit the evidence [REQUIRED]

The report is an artefact, not a scratch file. **This phase is not optional and the run is not
finished without it.**

```bash
git add specs/<TICKET>/qa-report.md specs/<TICKET>/qa/ <any test files written in Phase 2>
git commit -m "test(<scope>): QA report and coverage gaps (<TICKET>)"
git status --porcelain     # must print nothing
```

An uncommitted report is a report that does not exist: the queue runs in a throwaway worktree, so
the file disappears with it, and `/sdlc:ship` refuses to run on a dirty tree — an unattended task
stalls here with all the work already done. Verify with `git status` before you report success; if
it prints anything, you are not done.

---

## Phase 5: Hand off

```
## QA complete — <TICKET>
Verdict: PASS | GAPS (<n> findings, <n> blocking)
UC coverage: <n>/<n> automated · Tests: <before> → <after> · Skipped: 0
Report: specs/<TICKET>/qa-report.md (committed as <sha>)

## Next
PASS → /sdlc:scope-check <TICKET>, then /sdlc:ship <TICKET>
GAPS → fix the blocking findings, then re-run /sdlc:qa <TICKET>
```

When running under `aisdlc`, scope-check is the next automated phase. It reads
`specs/<TICKET>/spec.md` `In:`/`Out:` sections and diffs the branch against
the declared scope, writing `specs/<TICKET>/scope-report.md`. A `GAPS` verdict
from scope-check does not stop the pipeline but is visible in the review phase.
A `BLOCKED` verdict (a file matches the repo-wide prohibition list) stops the
pipeline before ship.

---

## Not to be confused with

- **A test-writing agent** — writes tests on request. This command decides *which* tests are
  missing and why, then delegates the writing.
- **A code review agent or human review** — judges code quality, style, and maintainability. This command
  judges only one thing: does the code do what the spec said. Both belong on an agent-written
  PR; neither substitutes for the other.
- **Deployment readiness checks** — whatever your project runs before a release. Downstream of
  this, and not a substitute: passing QA says the code matches the spec, not that it is safe to
  ship on a Friday.
