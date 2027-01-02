# AI SDLC — the operating manual

How to run software delivery where agents write the code and people own the specification, the
harness, and the judgement calls. This is the reference for the `/sdlc-*` commands, the `aisdlc`
queue, and the four harness skills.

## The shift

Spec-driven development wrote requirements for humans: prose to align a team before people wrote
code. The artefacts here look similar and function differently — they are **fuel for agents**.
A paragraph a person reads charitably, an agent reads literally, so ambiguity stops being a
communication risk and becomes a defect that ships.

Three consequences shape everything below:

1. **Throughput stops being bounded by typing.** When the constraint moves off the keyboard, the
   new constraints are specification quality, review capacity, and test coverage.
2. **The developer's product is the pipeline, not the patch.** You stop making one pair of shoes
   well and start running the factory: the router, the playbooks, the test floors, the queue.
   A defect in the harness reproduces across every task; a defect in one patch does not.
3. **Review is the scarce resource.** Generating a hundred pull requests is easy. Making a hundred
   pull requests *worth someone's attention* is the actual engineering.

## The loop

| Step | Who | Artefact |
|------|-----|----------|
| `/sdlc:brainstorm`, `/sdlc:discover`, `/sdlc:backlog` (optional) | human with an agent | `specs/briefs/*.md`, issues |
| `/sdlc:chart <destination>` (optional, an effort larger than one session) | human with an agent, one decision per session | `specs/briefs/map-<slug>.md` + one tracker issue per open decision; `guard pre-write` blocks writes outside the specs and briefs dirs while the map is open |
| `/sdlc:init` (once per repo) | agent proposes, human approves | `CLAUDE.md`, `.claude/playbooks/`, `.claude/rules/`, `.claude/sdlc.md`, `.claude/trackers/`, `.claude/browsers/` |
| `/sdlc:slopguard-setup` (offered at the end of `init`) | agent proposes, human approves each install | `slop-guard` plugin enabled (project scope: `.claude/settings.json`), the stacks' pinned linters installed via `slopguard doctor --install`, optional `.slopguard.json` and adopted baseline linter configs |
| `/sdlc:update` (after each plugin upgrade) | agent proposes, human approves | descriptor operations, `.claude/sdlc.md` fields and `.aisdlc/config.json` keys brought up to the installed version; drift in the router, playbooks and rules reported, never rewritten |
| `/sdlc:spec <TICKET>` | agent drafts, human corrects | `specs/<TICKET>/spec.md`, `status: draft` |
| `/sdlc:mockup <TICKET>` | agent builds, business reacts | `specs/<TICKET>/mockup/index.html` |
| **Approve** | **human only** | `status: approved`, committed — or, for a bug, the `bug` label on the issue |
| `aisdlc add` / `run` — or `aisdlc pull` / `loop`, which take the oldest `bug`-labelled issue nobody holds | queue | worktree + branch per task |
| `/sdlc:triage`, `/sdlc:root-cause` (issue route) | agent, read-only | `specs/GH-<n>/spec.md` with `kind: bugfix`, root cause in Context |
| `/sdlc:implement` | agent, unattended | commits per UC, or `BLOCKED.md` |
| `/sdlc:qa` | agent, unattended | `specs/<TICKET>/qa-report.md`, PASS/GAPS, screenshots for UI UCs |
| `aisdlc scope-check` | queue, native bash | `specs/<TICKET>/scope-report.md`, PASS/GAPS/BLOCKED — BLOCKED stops before ship (`specs/<TICKET>/`, AGENTS.md, CLAUDE.md, .claude/ are never classified) |
| `/sdlc:ship` | agent, unattended | draft PR labelled `ai-sdlc` + `review` |
| `/sdlc:review` | agent, unattended | `APPROVED` → `merge-ready`, or `CHANGES_REQUESTED` and an autofix loop; approved spec stays read-only during code-review autofix. Required scope gaps and every change-budget finding escalate as `⚠ NEEDS HUMAN` (PR labelled `blocked`) |
| `/sdlc:continue`, `/sdlc:fix-pr`, `/sdlc:autopilot` | agent, on demand | a stalled PR driven to `merge-ready` |
| `/sdlc:merge` | **human only** | the decision that still cannot be delegated, now with its gates checked |
| `/sdlc:close-fixed`, `/sdlc:changelog`, `/sdlc:retro` | agent, on a schedule | closed issues, a changelog PR, a ranked list of what the harness cost |

Everything before the approval line is cheap to change. Everything after it is an agent acting on
your behalf without supervision. Spend your attention accordingly: **an hour on the spec is worth
a day of reviewing what the spec failed to say.**

## Where the leverage actually is

### The spec is the only gate

`/sdlc:implement` has no plan-review step. That is not a corner cut for speed — it is what makes
the work queueable, and it moves all the risk to one reviewable artefact. Which is why the queue
refuses a spec that is not `approved`, refuses one with unresolved open questions, and checks both
again inside the worktree before spending a token.

The section that earns its keep most is `Out:`. It is the only thing standing between "add a
balance endpoint" and an agent helpfully restructuring the money handling on its way past.
A file listed verbatim (exact path, no glob characters, no trailing `/`) in `In:` is exempt from `Out:` matching even if `Out:` cross-references it; repo-wide prohibited paths always win regardless.

### Context is routed, not concatenated

A single large `CLAUDE.md` makes every instruction weaker: the model reads all of it for every
task, and adding a rule dilutes the rest. The hierarchy — router table → task playbook →
path-scoped rule — means a migration task loads migration instructions and nothing about Helm.
Cheaper, and measurably better at following what it did load. See the `task-router` skill for the
budgets and the diagnosis steps.

Routing only helps for files that load, and where a session starts decides that. Claude Code
reads `CLAUDE.md` from the start directory and every directory above it. Codex reads one
`AGENTS.md` per directory from the project root down to the start directory. Neither reads a
second repository's instruction files by default, and a file that did not load raises no
error. The `task-router` skill has the table per host and the check to run, recorded with the
host version because these rules change between releases.

`/sdlc:init` and `/sdlc:update` run the installed plugin's read-only `bin/router-check`. A file
row needs the named file in the project. An `/sdlc:` command needs that command in the plugin,
regardless of arguments. The final `Anything else` row uses the root instructions and path-scoped
rules without another playbook. `make templates TARGET=<dir>` from a harness checkout copies raw
templates only: fill in the placeholder paths and write the rules yourself.

Put the destination first: a backtick-quoted relative `.md` path or run `/sdlc:<name> <args>`.
Command arguments and parenthesized explanatory examples are not extra destinations; two explicit
destinations outside those notes produce `NO-DEST`. A blank, typo or prose-only last row also
produces `NO-DEST`, not a fallback. Keep the final fallback label and destination as shipped in the
template. For a manually translated router, end the final fallback explanation with
`<!-- router-check: fallback -->` to declare the same root-instructions-and-path-scoped-rules
semantics explicitly. A marker alone or on a non-final row is not a fallback.

### Tests are a net, and nets are judged by hole size

Agent defects are scattered and specific rather than systematic, so **the number of behaviours
pinned matters more than the elegance of any single test.** One integration test per `UC-<n>`
carrying its id, a unit test per public symbol, a case per error branch and validation rule. The
UC id in the test name is what makes spec coverage a `grep` instead of a judgement call.

The rules that cannot bend: never delete a test, skip a test, or loosen an assertion to get green.
Those are enforced by a `Stop` hook rather than by good intentions, because an agent under pressure
to produce a green run will otherwise take the shortest path to green.

Obsolete tests are the exception, and a human names them: an entry `<path-or-glob> <reason>` in
`.claude/retired-tests` lets that deletion through — past the `Stop` hook and the runner's `verify`
gate alike. Unattended runs read the ledger from the default branch only, so no agent can approve
its own deletion.

### A plan may be large; a pull request may not

Throughput is worthless if the review at the end is a rubber stamp, and review quality falls off
a cliff with size. The numbers behind the defaults:

| Signal | What the evidence says | Source |
|---|---|---|
| Added lines | Defect-finding degrades past ~400 reviewed lines; 200–400 LOC in 60–90 min yields 70–90% of findable defects | [SmartBear / Cisco review study](https://smartbear.com/learn/code-review/best-practices-for-peer-code-review/) (vendor telemetry, single org) |
| Added lines | "100 lines is usually a reasonable size for a CL, and 1000 lines is usually too large"; reviewers may reject a change for size alone | [Google eng-practices, Small CLs](https://google.github.io/eng-practices/review/developer/small-cls.html) (guidance) |
| Files | Each extra file in a PR cuts the odds that any given file gets a review comment by 8.7%; latent-bug risk is lowest near ~10 files | [arXiv 2609.22610](https://arxiv.org/abs/2609.22610) — 330,343 PRs, 182 projects (peer-reviewed preprint) |
| Modules | Co-changes spanning different subsystems produce more defects than co-changes inside one | [D'Ambros, Lanza, Robbes, WCRE 2009](https://www.inf.usi.ch/lanza/PUBS/P/DAmb2009e.pdf); change entropy: [Hassan, ICSE 2009](https://dl.acm.org/doi/10.1109/ICSE.2009.5070510) |
| Merge latency | 500+ line PRs average 9 days to merge; 50-line PRs merge ~40% faster and are reverted 15% less than 250-line ones | [Graphite](https://graphite.com/blog/the-ideal-pr-is-50-lines-long) (vendor telemetry, methodology disclosed) |

So the harness budgets the change instead of hoping: **400 added lines, 15 files, 3 modules**, with
a hard ceiling of **3000 added lines** past which `scope-check` returns `BLOCKED` and the queue
stops before ship. Deleted lines, generated output, vendored trees, lock files (`package-lock.json`,
`yarn.lock`, `poetry.lock`, `uv.lock`, and similar) and the specs directory never count — removing
code is not a large change to review.

The budget binds at planning time, not at review time: `/sdlc:spec` estimates the surface from the
paths in `Context` plus their call sites, and calls `/sdlc:decompose` when the estimate breaks a
number. Decomposition picks a seam that keeps every intermediate state shippable — walking
skeleton, vertical slice, seam-first for shotgun surgery, expand/contract for data shapes, and a
separate slice for anything mechanical. A 300-file rename is reviewable by pattern; the same
rename mixed with logic is not, which is why a spec may declare its own wider `Change budget:`
and why a mechanical slice never carries behaviour.

Two numbers deliberately disagree with the research. The 3000-line ceiling is far above what any
source would defend as reviewable — it is the outer bound on damage, not a target. And the file
and module budgets produce `GAPS`, not `BLOCKED`: no primary source justifies blocking on module
count alone, so it starts a decomposition conversation instead of stopping the run.

### Structural erosion

Size gates measure how much code changed; the structural gate measures whether it got worse. Each
`scope-check` run invokes `lizard --csv` on the before and after versions of every changed code
file (Added/Modified/Renamed, extensions: `py js jsx ts tsx go php java kt kts cs rb rs mjs cjs
mts cts`) and appends a `## Structure` section to `scope-report.md` with:

- **Erosion before and after** — `erosion = Σ(mass, CC>10) / Σ(mass)` where `mass(f) = CC(f) ×
  sqrt(SLOC(f))`. This is the SlopCodeBench v2 §2.3 metric; the paper found erosion rises in 77%
  of agent trajectories and agent code erodes 5× faster per checkpoint than human repositories.
- **Functions newly crossing CC > 10** listed with `CC before -> after` and SLOC.
- **Largest CC increase** across all changed functions.
- **Findings** when thresholds are exceeded (default `Erosion delta max: 0.05`,
  `New hotspots max: 0`).

Finding severity in `/sdlc:review`: `erosion:` and `new hotspot:` findings are `[major]`;
`hotspot over 25:` findings (any function newly above CC 25, regardless of the max) are
`[blocker]`. The remedy is always splitting the function or `/sdlc:decompose`, never "try harder
in review". Structure findings promote a `PASS` verdict to `GAPS`; they never cause `BLOCKED`.

If `lizard` is absent from the runner PATH, `scope-check` writes `skipped: lizard not installed`
and continues — the gate is advisory when the tool is missing. Raise the thresholds in
`.claude/sdlc.md` under `## Change budget` for a mechanical refactor that legitimately increases
function length.


### Independent review passes

`/sdlc:review <pr#>` runs one code reviewer unless you pass `--adversarial` or set
`review-adversarial: true` in `.claude/sdlc.md`. Spec-only changes use the five spec lenses
without launching either code pass.

Each code pass starts a new `code-reviewer`. The second gets the PR worktree and base commit
instead of the aggregate diff. It examines the commit history first. Both see the same CI and
conflict signals, but the caller keeps the first pass's findings and verdict out of the second.
The stricter verdict wins. Matching file and line collapse to one finding at the higher severity;
only findings unique to the second pass carry `(adversarial)`. The report shows per-pass counts
before the merged totals. After an autofix push the same process starts over at the new head.

For each adversarial pass the reviewer needs the common ancestor of the PR head and the actual
target branch, not the profile's default branch. The caller fetches that branch from `origin`
for GitHub, or uses the local target branch for a file-backed tracker. If the branch is missing
or the checkout lacks history, restore it before retrying. An unresolved base blocks review.

The reviewer does not request persistent agent memory. Claude Code therefore has no reviewer
memory to preload or extra editing tools to grant through that feature. Existing notes are not
deleted. Project-wide memory settings and other agents are unchanged. This is not a filesystem
sandbox: both passes still need the same checkout and shell access for verification.

With both CLIs installed, run `node --test plugins/sdlc/tests/reviewer_memory_test.mjs` in
the harness repository to inspect dispatches offline. It uses disposable homes and a loopback
endpoint to check the inputs and tool lists, not to judge review quality.

### QA before humans

When a queued review finishes, the local tracker records the recommendation in the lock-release
comment. Releasing a lock is not permission to add a formal approval.

`auto-qa` re-derives the use cases from the spec *before* reading the implementation. Reading the
code first makes any reviewer — human or agent — agree with it. The verdict is the first line of
the PR body, so a reviewer knows in one second whether this branch deserves the next ten minutes.

`GAPS` must mean gaps. The moment `PASS` sometimes means "nearly", reviewers go back to reading
every diff and the pipeline's value collapses.

### Review and QA materials

Install the SDLC plugin outside the worktree being reviewed. No `skills/` directory or `Skill`
tool is required in the consumer project. The command passes absolute paths, not copies of
the rules. Both normal and adversarial reviewers read the installed `code-review` checklist,
severity scale and verdict rule. A specs-only diff uses the five spec lenses directly, without
a code reviewer. Only HTTP routes and REST/OpenAPI changes need `rest-api-design`; GraphQL
schemas and resolvers need `graphql-api-design`. A mixed change uses both.

Review and QA use the verification table in `.claude/sdlc.md`. For missing or stale rows they
follow the installed `dense-testing/references/ci-matrix.md` discovery guide. To diagnose a
consumer installation, run these from the target worktree with `root` set to the absolute
directory of the active SDLC plugin. Use the host-provided `CLAUDE_PLUGIN_ROOT` or
`GROK_PLUGIN_ROOT`, the SessionStart root, or the installed command's parent plugin directory;
never find a plugin by searching the reviewed checkout. An unavailable root blocks review.

```bash
"$root/bin/review-materials" spec
"$root/bin/review-materials" code profile             # ordinary code
"$root/bin/review-materials" code discover rest graphql
"$root/bin/review-materials" qa discover
```

The helper resolves installation-directory aliases and executable symlink chains to the physical
plugin root, which must be outside the reviewed Git worktree. Required plugin materials and
`.claude/sdlc.md` in `profile` mode must be readable, nonempty regular files: a symlinked file
or parent directory is rejected, including a profile link whose target stays in the worktree.
Use a real profile file, not a link; `discover` is for missing/stale verification rows, not a
fallback that silently bypasses an unreadable or redirected profile.

The output names the files to read; it is not proof that checks passed. If a required file
cannot be read, review stops with `NEEDS HUMAN` rather than approving, and a missing QA
matrix is a blocking `GAPS`. Check the reported path and repair or reinstall the plugin.
Do not add replacement rules to the PR.

The queue accepts review only with one final standalone `Verdict: APPROVED` line (followed
only by optional `PR:`/`Issue:` chain markers). Missing, unknown, contradictory, quoted or
non-final verdicts and any `NEEDS HUMAN` fail closed, keep the worktree and release the PR lock
as `blocked; needs human`, with no synthetic review. A valid `CHANGES_REQUESTED` also fails
and keeps the worktree, but is recorded as changes-requested, not blocked. Command wrappers
preserve this distinction and never replace a blocked result with an earlier approval.

### Cheap models are the target

If the pipeline only works on the most expensive model, the harness is carrying none of the weight.
`make harness-eval MODEL=haiku` measures that directly. When a scenario fails on Haiku, the defect
is in a file you own: a router row that reads ambiguously, a rule that implies instead of stating,
a UC with nothing observable to assert. Fixing those makes the expensive model better too.

Acceptance bar for a harness change: Sonnet passes every scenario, Haiku passes all but one,
counted over graded cells. A cell that never reached the scorer (no task, no branch, pipeline not
`done`) is reported as ungradeable and still fails the run, but never counts as an allowed miss.

Every cell is appended to `evals/harness/results.jsonl`, tagged with a digest of the instruction
tree (`plugins/sdlc/{commands,skills,agents,prompts,templates}` plus the sandbox fixture's
`CLAUDE.md` and `.claude/`) and of the scenario's own files. The run table's `DELTA` column
compares each cell with the last result for the same scenario and inputs on a different harness,
so an instruction edit shows up as `FAIL→PASS improved` or `PASS→FAIL REGRESSED`. Commit the
ledger lines with the instruction change they measure.

**Measured baseline** — `go-endpoint` (3 use cases, Go, contract change) on Haiku:

| | turns | cost | wall clock |
|---|---|---|---|
| `/sdlc:implement` | 29 | $0.22 | 154 s |
| `/sdlc:qa` | 6 | $0.37 | 164 s |
| **total** | | **$0.59** | **5.4 min** |

10/10 assertions: a test per use case carrying its id, the contract updated in the same commit,
integer serialisation preserved, zero skips, QA verdict `PASS` and committed. QA earned its place —
it started the service and confirmed each result against the running instance with `curl`, rather
than trusting the tests it had just read.

Two things this number is worth reading for. QA is 63% of the cost for a three-use-case change,
which makes it the first candidate for tuning: it re-reads the spec, the diff and the tests, then
runs the suites again. Measure before picking a fix — scope `auto-qa`'s reading to the diff plus the
spec, or run QA at a lower effort setting than implement — and never tune it by weakening what QA
checks.

The second is what changed between an earlier run of the same scenario ($1.53, 12 minutes, QA at 12
turns) and this one ($0.59, 5.4 minutes, QA at 6 turns). Nothing about the model changed. Two
instructions did: the commands got an unmissable first-action file check instead of a gate buried
mid-document, and the queue stopped inheriting whatever permission rules the developer happened to
have. Both of those were wandering, and wandering is what agent work actually costs.

### Skill activation is measured, not assumed

`make eval-dry` checks data only. With `ANTHROPIC_API_KEY`, `make skill-triggers MODEL=haiku SKILL=task-router,harness-eval`
runs each selected repository query in a disposable Claude Code session outside CI. **This costs
money** ($0.25 budget per case by default; omit `SKILL` for all sets). Only assistant `Skill`
calls count, not prose or file reads. Bare names and `sdlc:` names match once, except where
the host advertises both (for example `code-review` and `sdlc:code-review`). In that case a
bare call alone is `ambiguous_skill`, not a hit. Other prefixes stay distinct.
Claude's built-ins are part of the runtime; extra external plugins or tools make
the case unscorable. JSONL keeps case IDs, skill names, expected labels, outcomes, reasons, timestamps,
model, runtime version and digests. Keep `<file>.manifest.json` next to `<file>`: before the
first query it records the planned labels by set and the model, runtime version and digests.
`evals/harness/skill-triggers.sh --classify <file>` rejects partial runs, repeated IDs and
mismatched observations. A JSONL file alone cannot prove coverage.
Exit 0 means all TP/TN, 1 means a miss, false activation or unscorable case, 2 means invalid input
or setup. The script accepts `--budget <USD>`, `--timeout <seconds>` (default 120) and `--out <new-file>`.
`node --test evals/harness/skill_triggers_host_test.mjs` checks the CLI adapter with a free loopback
fixture, not the model's choices.

## Definition of done for a queued task

A task is done when **all** of these hold — this is what `/sdlc:qa`, `aisdlc scope-check`,
`/sdlc:ship` and `/sdlc:review` check:

- Every `UC-<n>` in the spec has a passing test carrying its id.
- The full CI matrix for every touched stack is green, and skip count is zero.
- No file in the spec's `Out:` scope was modified.
- The contract directory, if this project has one, changed in the same commit as any handler whose contract moved.
- `qa-report.md` says `PASS`, with an explicit "not verified" section, and a screenshot per UI UC when a browser is configured.
- `scope-report.md` says `PASS` or `GAPS` (no `BLOCKED`); any `GAPS` entries reviewed and
  accepted by a human. Any `## Structure` `[blocker]` findings (`hotspot over 25:`) must be
  resolved; `[major]` findings (`erosion:`, `new hotspot:`) require a waiver or a split.
- The PR is a draft, labelled, with the riskiest changes called out by `file:line`.
- `/sdlc:review` returned `APPROVED`: no blocker, no unwaived major.

Anything less is `GAPS` or `BLOCKED`. Both are successful outcomes of an unattended run — the
failure mode to fear is a confident PR that quietly does the wrong thing.

## Metrics worth tracking

`aisdlc status` and each task's `result.json` carry the raw numbers. Read them in four groups
and never add a number from one group to another: what the agents spent is not what the team
got. `/sdlc:retro` prints the same four groups.

| Group | Metric | Why it matters | Where |
|-------|--------|----------------|-------|
| Agent time and cost | $ per merged PR | The economics, per task and per model | `.aisdlc/tasks/*/task.json` → `cost_usd` (null for subscription-billed runs) |
| Agent time and cost | Agent minutes | Activity, not delivery: it can rise while merged work stays flat | `task.json` → `phase_log[]`, `ended − started` |
| Human attention | `BLOCKED` rate and reasons | Every stop waits for a person; recurring reasons are a spec-format or playbook defect | `BLOCKED.md` files |
| Human attention | Retries and PRs labelled `blocked` | Events that needed a person. Minutes of attention are not recorded, so the report prints `n/a` instead of an estimate | `task.json` → `attempts`; PR labels |
| Human attention | Review latency | The bottleneck once generation is cheap | PR open → merge |
| Defects and recovery | First-pass QA rate | `PASS` without human intervention — the harness's real score | QA verdicts |
| Defects and recovery | `GAPS`, review-loop and failed counts; recovered by retry | How often the first attempt was wrong, and whether a retry repaired it | `/sdlc:retro` classes; `task.json` → `attempts` |
| Defects and recovery | Haiku pass rate | Independence from the top model | `make harness-eval MODEL=haiku` |
| User effect | PRs merged per week | The throughput claim, tested | `gh pr list --label ai-sdlc --state merged` |
| User effect | Generated / merged | Work produced against work accepted | `/sdlc:retro` |

Watch the ratio between generated and merged. A rising generated count with a flat merged count
means the harness is producing work that reviewers reject — noise dressed as throughput.

The last group stops at the merge. The pipeline records nothing about what a merged change did
for a user, so that judgement stays with a person. A report that shows only the first group
measures how busy the agents were.

## Session recording

Each phase that invokes a runtime appends one entry to `sessions` in `task.json`:
`{phase, runtime, session_id, transcript, started, ended}`.
Phases that run natively (`scope-check`, `verify`) add no entry.

| Field | claude | omp |
|-------|--------|-----|
| `session_id` | `.session_id` from `<phase>.json`; `null` if absent | UUID after `_` in `<ts>_<uuid>.jsonl` under `sessions/` |
| `transcript` | `$HOME/.claude/projects/<enc>/<sid>.jsonl` — `<enc>` = worktree path with `/` `.` → `-` | absolute path of that file |

`runtime_version` records the first line of `<runtime> --version`, set once per task.

## Queue configuration

The queue runner reads per-repo defaults from `.aisdlc/config.json`, written by `/sdlc:init`.
Where overrides exist, precedence is CLI flag > `.aisdlc/config.json` > environment variable > built-in default.

| Setting | Config key | Env variable | Default | Notes |
|---------|------------|--------------|---------|-------|
| model | `model` | `AISDLC_MODEL` | `sonnet` | Any model name accepted by `claude --model` |
| per-phase budget | `budget` | `AISDLC_BUDGET` | `5` | USD ceiling per phase, enforced by `claude` only; ignored when `billing=subscription` and on the `omp` runtime, which has no spend cap |
| base ref | `base` | `AISDLC_BASE` | auto-detected | Branch or remote ref to branch from |
| workers | `workers` | `AISDLC_WORKERS` | `3` | Parallel workers for `aisdlc run` |
| label | `label` | `AISDLC_LABEL` | `ai-sdlc` | PR label applied by ship |
| specs dir | `specs_dir` | `AISDLC_SPECS_DIR` | `specs` | Root for spec files |
| verification commands | `verify` | — | *(required for the verify phase)* | A non-empty array of shell commands, e.g. `["make verify"]`. `add` checks the list before scoring or claiming; `verify` runs the current commands in order in the task worktree. |
| billing | `billing` | `AISDLC_BILLING` | `api` | `api` or `subscription` — see below |
| runtime | `runtime` | `AISDLC_RUNTIME` | `auto` | `auto` (omp if installed, else claude — resolved at `add` and stored on the task), `omp` or `claude`. No installed runtime → `add` refuses |
| model roles | `model_roles` | — | *(absent)* | Maps `smol`/`default`/`slow` roles to model names; see below. Absent = today's behaviour |
| pull label | `pull_label` | `AISDLC_PULL_LABEL` | `bug` | The approval label `aisdlc pull` selects on |
| loop interval | `loop_interval` | `AISDLC_LOOP_INTERVAL` | `900` | Seconds between `aisdlc loop` ticks |
| readiness min | `readiness_min` | — | `null` | Config-key only; absent or null disables add-time spec scoring. Set to an integer 0–100 to opt in; `aisdlc add` refuses specs that score below the threshold. Uses `model_roles.smol`. |
| max open PRs | `max_open_prs` | `AISDLC_MAX_OPEN_PRS` | *(null — unlimited)* | Stop popping tasks when open PRs ≥ N; fail-closed on count error |
| max run spend | `max_run_usd` | `AISDLC_MAX_RUN_USD` | *(null — unlimited)* | Stop popping tasks once run-wide API spend ≥ $X; all-subscription queues warn and ignore |

`/sdlc:init` runs the installed `bin/verify-config --write .` after writing the profile.
The helper derives `verify` from `.claude/sdlc.md`: prefer **One command that runs everything**;
otherwise take each stack row's Lint → Types → Tests commands in order. Separate backticked
commands in a cell become separate entries. Placeholders, `none`, `—`, blanks, HTML comments
and parenthesized annotations (including alternative local commands) are ignored. Commands
are read, never executed. No commands produces `[]` and a warning that admission is blocked.
Init and update use `bin/verify-config` as their only config writer, including creation.
`--defaults '<JSON>'` proposes only absent keys; omit `verify` because only the actual profile
may supply it. `--write` applies the proposal after approval; without it the helper is read-only.
An existing `verify` key contributes no proposal and retains its exact raw JSON value, including
whitespace, quotes and escapes in `[]`, `null` or operator-supplied values. This holds when
other defaults are missing and when `--stamp '<version>'` changes the harness version.
The writer splices only absent members and the top-level version value, never serializes the
existing object; other operator settings stay untouched. `/sdlc:update --check` never writes.
Phase 7 stamps only after every planned change and required authentication/label operation
succeeds; failures, refused writes and deferred changes leave the previous version recorded.

`add` normalizes comma- and whitespace-separated phase lists once before admission and
snapshotting; tabs and newlines work too. An explicit empty list, or one emptied by `--no-pr`,
is refused. `--no-pr` removes ship and review, not scope-check or verify. Invalid verification
configuration exits **78** before claims, readiness scoring or queue writes. `pull` stops on
78 rather than retrying another issue; the fleet loop operator must fix the config.

### Run-admission caps

`--max-open-prs N` and `--max-run-usd X` are checked, under one admission lock, before every
task `aisdlc run` pops; in-flight tasks always finish. The PR count comes from the tracker
(local `prs.jsonl`, or every page of GitHub's open pulls); a count that cannot be obtained
stops the run with a non-zero exit. The spend cap sums only this run's numeric `cost_usd`
deltas — subscription nulls are never counted as zero, and an all-subscription queue warns and
ignores the cap. `aisdlc status` names the limit that stopped the last run.

### billing = subscription

On a Claude Pro/Max subscription the CLI reports no per-token cost, so every phase records
`total_cost_usd: 0`. Zero is indistinguishable from "a phase that ran instantly and did
nothing useful", which is exactly the class of silent failure the queue tries to surface.
Setting `billing: subscription` makes the difference explicit:

- `--max-budget-usd` is **not** passed to `claude`. A spend cap that cannot be enforced reads
  as a guarantee; omitting it is more honest and has no effect on behaviour.
- `cost_usd` in `task.json` is recorded as JSON `null`, not `0`. A null unambiguously means
  "cost data unavailable" rather than "this task was free".
- The phase log notes the billing mode: a log read weeks later explains its own missing numbers.
- `/sdlc:retro` renders null costs as `n/a` and excludes them from averages. The `$ per merged PR`
  metric shows `n/a — subscription billing` when all tasks in the window have null cost.

The zero-turn failure check is **unaffected**: a phase that completes with `num_turns == 0` is
still a hard failure regardless of billing mode. That guard is what prevents a silent no-op from
being reported as a successful PR; billing mode has no bearing on whether Claude ran.
A companion guard runs after `implement`: if the phase exits cleanly but the branch diff is empty
(excluding `specs/<TICKET>/` and agent-config paths), the runner fails immediately with `phase 'implement' failed — it changed no file; see implement.json for why` and does not run later phases.
A third guard runs after **every** phase: HEAD must still be on the task branch
(`ai/<TICKET>-<id>`). An agent that ran `git checkout -b` or detached HEAD committed work that
verify, ship and review never read, so the task fails with `phase '<phase>' moved the worktree
off the task branch <branch> onto <where> — …` and keeps the worktree exactly as the agent left it.

### model_roles

The optional `model_roles` key maps three role names to concrete model names, routing different
queue phases to different models without touching any agent file.

| Role | Queue phases | Commands delegating to `sdlc-scribe` |
|---|---|---|
| `smol` | `scope-check`, `ship` | `close-fixed`, `merge-buddy`, `changelog` |
| `default` | `implement`, `qa`, `triage` | — |
| `slow` | `review`, `root-cause` | — |

Resolution is snapshotted into `task.json` at `aisdlc add` time as a `models` map covering every
phase of that task. `run_phase` uses `.models[<phase>]` when present, falling back to `.model`.
When `model_roles` is absent, no `models` key is written and every phase uses the task's single
model — behaviour identical to today.

Role values are opaque strings passed to `claude --model`; the harness never interprets them.
Omitting a role resolves to the task's `model`.

The command column is a different mechanism from the phase column: those three commands dispatch
the `sdlc-scribe` agent for their read-heavy collection step — the `list-prs` / `get-pr` sweep and
the parsing — and keep every mutation and every gate in the calling session. The agent's own model
comes from its frontmatter, so what `model_roles` controls there is only whether the dispatch
happens at all. `followup` deliberately does not delegate: its single comment read is smaller than
the dispatch that would carry it.

`make validate` requires `plugins/sdlc/agents/sdlc-scribe.md` beside the other two agents.
Both session-start banners list it as a read-only collector that runs only when `model_roles` is set.

`merge-buddy` uses the plugin's read-only `bin/scribe-dispatch` selector: the presence of the
`model_roles` key selects the collector; its absence selects inline reads. Missing config also
selects inline reads, while malformed config stops collection. This changes neither the fields
collected nor the caller's four merge gates.

Run `node --test plugins/sdlc/tests/merge_buddy_dispatch_test.mjs` for a free, opt-in host check
(requires the real `claude` CLI, Node, Bash, jq and git). A loopback synthetic controller invokes
the installed command with and without `model_roles`, executes the descriptor reads against a
disposable local tracker and compares project contents before and after. It checks real tool
transport and dispatch selection, not model attention, gate judgement or instruction following.
The host check uses the descriptor's `check-merge` reads when available, retaining `get-pr`
compatibility for older descriptors.

```json
{"model": "sonnet", "model_roles": {"smol": "haiku", "slow": "opus"}}
```

## Archive

Every task that reaches a terminal status (`done`, `failed`, `refused`, `cancelled`) is
automatically archived before its worktree is removed. The archive is local-only and private:
nothing is uploaded or synced.

**Location:** `$AISDLC_ARCHIVE` when set; otherwise
`${XDG_DATA_HOME:-$HOME/.local/share}/aisdlc/archive`.
Set `AISDLC_ARCHIVE=off` to disable archiving entirely.

**Layout:**
```
<root>/
  index.jsonl               — one JSON line per archived task (append-only, flock-ed)
  <repo-slug>/              — <basename>-<8 hex of sha256 of absolute repo path>
    <YYYY-MM>/
      <task-id>/            — first run
        manifest.json       — all task metadata + redaction counts + per-file sha256 map
        task.json           — copy of .aisdlc/tasks/<id>/task.json
        phases/             — *.log and *.json for each phase that ran
        spec/               — spec.md, qa-report.md, scope-report.md, verify-report.md,
                              pr-body.md, BLOCKED.md (whichever exist at archive time)
      <task-id>.2/          — second run (after aisdlc retry), etc.
```

After cancellation before the first execution, that execution uses `<task-id>.1/`.
An existing archive directory is never overwritten.

**Redaction:** every archived text file is redacted before its sha256 is recorded.
Built-in rules: Anthropic/OpenAI API keys (`sk-ant-…` / `sk-…`), GitHub tokens
(`ghp_`, `gho_`, `ghs_`, `github_pat_`), AWS access key IDs, `Bearer <token>`,
PEM private key blocks, and `KEY=value` lines whose key contains `TOKEN`, `SECRET`,
`PASSWORD`, `API_KEY`, or `PRIVATE`. Each match becomes `[REDACTED:<rule>]`.
The live task files in `.aisdlc/tasks/` are **not** redacted — only the archive copy is.
`manifest.json` carries `redactions: {"<rule>": <count>}` across all archived files.
Temporary raw copies and newly created archive files are owner-only. The manifest uses
redacted task metadata; generated index records also pass through redaction.

**Phase provenance:** `manifest.phases` holds a per-phase log as
`[{name, verdict, session_id, started, ended}]`. Native phases (`scope-check`, `verify`)
always have `session_id: null`. Claude/omp phases record the session_id of the new sessions
entry appended by `run_phase`; the omp early-return path (command file absent) and retry
contamination both yield `null`. All phases that executed appear in order; phases that did not
run are absent. When archiving a legacy task record with no `phase_log`, `manifest.phases` is
`null`; no historical data is invented or modified.

**Model identity:** `manifest.model` preserves `task.json .model` (the base model recorded at
add time). `manifest.models` is the per-phase model map when `model_roles` are configured, or
`null` for single-model tasks. Both fields are `null` when the legacy task record lacks them.

A failed copy or redaction withholds the new archive and index entry. Archive errors
(including an unwritable root or full disk) log `archive failed: <reason>` to `run.log`
and never change the task's status or the runner's exit code. Existing archive entries
remain intact.

**Transcript copies:** agent session transcripts are copied into `sessions/` under the archive
task directory. For `claude` tasks, each `task.json .sessions[]` entry with a non-null
`transcript` path is copied as `sessions/<phase>-<session_id>.jsonl`. For `omp` tasks, every
`*.jsonl` in the task's `sessions/` directory is copied as `sessions/omp-<original-filename>`.
Missing or unreadable sources are recorded in `manifest.transcripts[]` as `copied: false`
with a reason; the rest of the archive is unaffected.
Set `"archive_transcripts": "off"` in `.aisdlc/config.json` or `AISDLC_ARCHIVE_TRANSCRIPTS=off`
to skip the transcript copy; `manifest.transcripts` is then the string `"disabled"`.

**betterleaks scanner:** when betterleaks v2 is installed on PATH or through the slop-guard
managed location, each archived file is scanned in JSONL mode (`--jsonl --analyze=false
--validate=false`) before the built-in regex pass. A scanner error (`rc > 1`), incomplete
scan (`scan.state != "complete"`), or decoded finding (`encodings`/`decode_depth > 0`) all
withhold the entire new archive and index entry; the diagnostic reason is logged to `run.log`
without exposing the credential. Literal findings are replaced with
`[REDACTED:betterleaks:<rule_id>]`; counts are merged into `manifest.redactions`.
When betterleaks is absent, the built-in regex pass runs unchanged.

**Opt-out:** set `Archive: off` in `.claude/sdlc.md` to disable all archiving for a repository
(checked after `AISDLC_ARCHIVE=off`). Use `/sdlc:retro --archive` to query the cross-repo
index. Use `aisdlc archive ls|show|grep|prune` to inspect and maintain the archive.

### Archive CLI

Four read-only or maintenance subcommands work against `$AISDLC_ARCHIVE` (or the default root).
`AISDLC_ARCHIVE=off` causes all subcommands to print `archive disabled` and exit 0.

**`aisdlc archive ls [--repo <slug>] [--status <s>] [--since <YYYY-MM-DD>]`**
Reads `index.jsonl` and prints one tab-separated row per matching entry:
`id | ticket | repo_slug | status | cost_usd | archived_at`.
All filters are optional; when omitted every entry is printed.

**`aisdlc archive show <id>`**
Finds all entries in `index.jsonl` where `.id == <id>` (multiple entries = retried tasks)
and pretty-prints each resolved `manifest.json`. Pass `<id>.<n>` to show a single attempt.
Exits non-zero and prints `not found: <id>` to stderr when no match exists.

**`aisdlc archive grep <pattern>`**
Searches the extended-regex `<pattern>` across `phases/*.log`, `phases/*.json`, and
`sessions/*.jsonl` within every task's archive directory, prefixing each match with the
archive-relative path. Never searches `manifest.json`, `task.json`, or `spec/` files.
Read-only; never modifies any file.

**`aisdlc archive prune --older-than <N>d`**
Removes archive task directories (and their `index.jsonl` entries) whose `archived_at` is
older than N days. The operation holds `index.lock` for the entire read-parse-filter-rewrite
cycle. Safety guards: the archive root itself is never removed; entries whose canonical path is
not a strict descendant of the root are skipped with a stderr warning; entries whose canonical
path is shared with a retained (younger) entry are skipped with a warning. A second prune when
no entries are below the cutoff exits 0 with no changes. Recommended retention: `--older-than 180d`.

**Cross-repo metrics:** `/sdlc:retro --archive` reads the archive `index.jsonl` to produce
pipeline metrics across all repos, not just the current repo's `.aisdlc/tasks/`. Use it after
running tasks in multiple repositories to see cumulative spend, failure rates, and top blocked
causes across the entire workflow.

## Failure modes

| Symptom | Real cause | Fix |
|---------|-----------|-----|
| `add` or `pull` refuses the `verify` configuration | Missing or empty array, or a blank or non-string entry | Set `verify` in `.aisdlc/config.json` to your project's checks. `/sdlc:update` proposes a missing key but preserves existing values. Neither `--force` nor `--no-pr` bypasses this check. |
| PRs look fine, reviewers keep finding gaps | Specs describe intent, not observable results | `spec-authoring`: rewrite UCs so a test can read the result |
| Agents drift into unrelated code | `Out:` scope is thin | Name the adjacent modules explicitly |
| The same mistake in every task | Harness defect, not a model defect | Hand it to a tool: a `verify` command, a lint rule or an eval assertion, then re-run the same scenarios (`harness-eval`, "From a repeated failure to a check"). An instruction line only when no tool can see it |
| Green suite, low trust | Density floors not applied, or tests assert on mocks | `dense-testing` |
| Only works on the top model | Instructions rely on inference | `harness-eval`: commands over intentions, examples over descriptions |
| Cost per PR climbing | Specs too large, or a model tier the work does not need | Split specs; `harness-eval`: compare models on the same scenarios before tuning |
| Every task pays for conventions it does not use | One root file loaded whole for every task | `task-router`: move conventions into playbooks and path-scoped rules |
| Review queue growing faster than merges | Generation outran review capacity | Queue fewer, larger-value tasks — throughput is merges, not PRs |
| `BLOCKED` on the same ambiguity repeatedly | The spec template is missing a section your domain needs | Extend the template, not the individual spec |
| Task status `refused` with `depends-on not met: <TOKEN>` | Dependent slice queued or run before its prerequisite merged | Wait for the prerequisite to merge; its `verify-report.md` must show `PASS` in the base tree |
| PR record missing after ship or clean | Worktree local tracker `.aisdlc/tracker` not linked to repo canonical | Automatic repo tracker symlinking ensures worktree records land at repo root |
| Task `failed`: `moved the worktree off the task branch` | The agent created or switched to its own branch inside the runner's worktree | Its commits sit on the branch named in the error, in the kept worktree; `aisdlc retry <id>` reruns on the task branch |

**Limitation — dependencies outside the pipeline:** if a prerequisite was implemented without
going through this pipeline it has no `verify-report.md`. Remove the `depends-on:` field from
the dependent spec before queuing it.

## What stays human

Not a temporary list — these are the parts where being accountable is the job:

- Approving a spec, and owning what it left out. For a bug, labelling the issue `bug` *is* that
  approval — `/sdlc:triage` records who did it in the generated spec.
- Deciding a test that contradicts the spec means the test is wrong, or the spec is.
- Hard-to-reverse calls: schema shape, contract breaks, IAM, anything touching money or PII.
- Applying infrastructure. Agents produce the plan; a person runs the apply.
- Merging. Automated `APPROVED` is a comment and `merge-ready` is a recommendation.
  You confirm the exact revision with your existing account. The queue never merges.
- Evidence. Nothing a synthetic panel says, and nothing tagged `[ASSUMPTION]`, counts as evidence
  in a brief; only a person can gather what does.

### Confirming a merge

Run `/sdlc:update` on existing projects to refresh `review-pr`, `check-merge` and `merge-pr`
together. Use your normal checkout and signed-in account. No separate user, signing key or
system configuration is required.

1. Run `/sdlc:merge 42` or `/sdlc:autopilot 42 --allow-merge`. Without the flag, autopilot
   stops at `merge-ready`. `--dry-run` and `/sdlc:merge-buddy` never prompt or write.
2. The helper checks the label, required CI, conflicts and latest QA report in order. Review
   the repository, PR number, base, full head SHA and entry point in the system dialog.
   Choose **Approve and squash** only if they match what you reviewed. **Cancel** is the default.
   A chat reply, a PR comment or a flag cannot answer the dialog.
3. The helper repeats the checks before writing. A changed request needs fresh confirmation.
   GitHub approval and squash target the confirmed SHA. For your own PR, the helper posts a
   comment instead of approving your own work. Branch protection still applies. For the local
   tracker, check out a clean base first; approval is recorded only after the commit succeeds.
   Local conflict checks need Git with `merge-tree --write-tree`.

The confirmation runs on the machine executing the command: Zenity at `/usr/bin/zenity` on
Linux or the system dialog through `/usr/bin/osascript` on macOS. If the dialog is unavailable,
the session is headless, or you cancel, the helper stops before approval. Review and merge
manually on the host instead. Use a trusted desktop and plugin installation. This check is for
the SDLC workflow; it does not isolate other programs with access to your desktop or credentials.

**Recovery:** The helper serializes attempts in `$(git rev-parse --absolute-git-dir)/aisdlc-merge/`.
If the squash fails, it tries to dismiss only the approval it just created. If the result is
uncertain, inspect `<pr>.pending.json`, the actual review and merge status, and, for local
merges, the index and tracker. Reconcile any incomplete operation before removing its journal
or a stale `lock` directory. Do not retry blindly or dismiss unrelated approvals.

## Host support

The harness runs on Claude Code, Codex, Grok, and omp. The queue runner runs on omp or Claude Code.

| Capability | Claude Code | Codex | Grok | omp |
|------------|-------------|-------|------|-----|
| Knowledge skills (`npx skills`) | ✓ | ✓ | ✓ | ✓ |
| Full plugin (marketplace install) | ✓ | ✓ | ✓ | ✓ |
| Interactive commands (`init`, `spec`, `mockup`, `implement`, `qa`, `ship`, `review`, …) | `/sdlc:<name>` | `$<name>` | `/<name>` | `/sdlc:<name>` |
| Unattended queue (`aisdlc run`) | ✓ | — | — | ✓ |
| `Stop` hook (test-deletion guard) | blocking | blocking | advisory (exit 0, stderr) | — |
| `PreToolUse` hooks (force-push guard, secrets) | blocking | blocking | blocking | extension adapter |
| Model roles (`model_roles`) | queue phases + `sdlc-scribe` delegation | — | — | queue phases + `sdlc-scribe` delegation; optional `@role` aliases |

On omp, hook enforcement arrives through an extension module (`plugins/<name>/extensions/omp.mjs`, declared via `package.json` → `omp.extensions`) that translates omp's `tool_call` events into calls to the same bash policies Claude and Grok use. Without that adapter the plugin installs as documentation with zero enforcement — omp has no `hooks/hooks.json` surface.

Where `model_roles` is configured, `close-fixed`, `merge-buddy` and `changelog` delegate collection to `sdlc-scribe` on Claude Code and omp, and run inline on Codex and Grok. Claude Code resolves the agent's model from its frontmatter; omp additionally resolves `@role` aliases through `modelRoles` in `.omp/config.yml` (see `plugins/sdlc/templates/omp/config.yml`). The queue's phase mapping works on both supported runtimes.

`/sdlc:init` writes both `CLAUDE.md` and `AGENTS.md` into the target repository. `AGENTS.md`
is the Codex entry point: it points Codex agents at the same three-tier instruction hierarchy
(`CLAUDE.md` → task playbook → path-scoped rules) and lists the Codex command for each
workflow step.
With both files in place Claude Code reads `CLAUDE.md` and, by default, skips `AGENTS.md`;
Codex loads `AGENTS.md` and reaches `CLAUDE.md` only by following it. Neither host reports a
file it skipped: check what a session loaded with the `task-router` skill.

## Credentials for the queue runner

`aisdlc run` shells out to `claude -p` — or `omp -p --mode json` for tasks whose runtime is
`omp` (the `auto` default when omp is installed), which loads this plugin through `--plugin-dir`
— and sets no credentials of its own: whatever authenticates that CLI authenticates the queue.

The queue loads Slop Guard for guarded model phases. Without an override,
Claude phases preserve an enabled marketplace installation and its plugin data;
otherwise they load the bundled sibling inline. Omp phases explicitly load the
bundled sibling until Slop Guard's separate marketplace migration is complete.
To use the [independent Slop Guard repository](https://github.com/emgiezet/slopguard)
now, clone it and set `SLOPGUARD_PLUGIN_DIR` to its root (the directory containing
`bin/slopguard` and `.claude-plugin/plugin.json`) before `aisdlc run`. This
override selects the independent plugin for either runtime. The runner checks
that path before invoking a model; a wrong override fails the task instead
of running unguarded. The PyPI `slopguard` command alone does not register
agent hooks.

omp forwards an unknown `/command` to the model as plain text and strips HTML comments from a
command before the model sees it, so the runner checks the command file exists and reads the
expanded prompt back from the event stream; an unexpanded one fails the phase. An API key is one option of four:

| Option | Environment variable(s) | Billed against |
|--------|------------------------|----------------|
| Pro / Max subscription | `CLAUDE_CODE_OAUTH_TOKEN` (run `claude setup-token` once) | plan message limits |
| API key | `ANTHROPIC_API_KEY` | per token, Console |
| Cloud provider | `CLAUDE_CODE_USE_BEDROCK=1` (or Vertex / Foundry) plus that cloud's credentials | AWS / GCP / Azure bill |
| LLM gateway | `ANTHROPIC_BASE_URL` + `ANTHROPIC_AUTH_TOKEN` | wherever the gateway routes |

Two things affect how the pipeline behaves:

- **`ANTHROPIC_API_KEY` wins if it is set.** A key in the environment overrides a subscription token
  and forces Console billing; the runner host must not export one when a subscription is intended.
- **Cost accounting goes quiet on a subscription.** The queue reads `total_cost_usd` from each
  completed phase. A subscription reports no per-token cost, so that value arrives as zero:
  `/sdlc:retro` will rank every task at `$0`, `make harness-eval` cost columns will read zero,
  and `--max-budget-usd` stops being the real ceiling — your plan's rate window is. The
  `num_turns == 0` check still catches a phase that never ran.

## Getting started

```bash
make sandbox                                    # hermetic Go + JS repo in the temp dir
cd /tmp/aisdlc-sandbox && make verify           # baseline must be green
aisdlc add SBX-1 --repo /tmp/aisdlc-sandbox --model haiku --no-pr --plugin-dir
aisdlc run --repo /tmp/aisdlc-sandbox --once
aisdlc logs <id>                                # read what it actually did
```

Then on a real repo: `/sdlc:init`, read what it generated and correct anything that reads wrong,
write one spec by hand with `/sdlc:spec`, run it through `/sdlc:implement` and `/sdlc:qa` while
watching, and only then queue anything. The first spec teaches you more about your harness than the
first ten queued tasks.
