<h1 align="center">aisdlc</h1>

<p align="center">
  <b>🧭 discover · 📝 spec · 🔨 implement · ✅ qa · 🚢 ship · 🔍 review · 🤝 merge</b><br/>
  An AI SDLC harness for Claude Code: 34 commands, 13 skills and a queue that turn an approved spec — or a labelled bug — into a reviewed pull request, unattended, on a cheap model.
</p>

<p align="center">
  <a href="https://skills.sh/emgiezet/aisdlc"><img src="https://img.shields.io/badge/install%20via-npx%20skills-blue.svg" alt="Install via npx skills" /></a>
  <a href="https://github.com/emgiezet/aisdlc/releases/latest"><img src="https://img.shields.io/github/v/release/emgiezet/aisdlc" alt="Latest aisdlc release" /></a>
  <a href=".github/workflows/validate.yml"><img src="https://github.com/emgiezet/aisdlc/actions/workflows/validate.yml/badge.svg" alt="Validate" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-green.svg" alt="License: MIT" /></a>
</p>

Agents write the code; people own the specification. That is spec-driven development with the
emphasis moved: the spec is not a document that aligns humans before they type, it is the input
an agent executes without supervision. Everything the harness adds exists to make that safe on a
cheap model — a task router so an agent loads only what its task needs, a spec format whose
acceptance criteria are observable, hooks that make deleting a test impossible, an independent QA
pass, a review pass, and an eval harness that measures all of it on Haiku.

Measured on the bundled sandbox, Haiku, a three-use-case Go change: **10/10 assertions, $0.59,
5.4 minutes** — a test per use case carrying its id, the API contract updated in the same commit,
zero skipped tests, and a QA verdict reached by starting the service and checking it with `curl`.
The full numbers are in [`docs/ai-sdlc.md`](docs/ai-sdlc.md).

## ⚡ 30-second quickstart

**Skills only — any agent** (Claude Code, Cursor, Codex, OpenCode and [75 more](https://github.com/vercel-labs/skills#supported-agents)):

```bash
npx skills add emgiezet/aisdlc --skill '*'
```

That installs the thirteen knowledge skills — the spec format, the test-density rules, the
architecture-review tier table, the pipeline contracts — so any agent you already use writes
specs and tests the way this harness expects. Drop `--skill '*'` to cherry-pick.

**The full pipeline — Claude Code, Codex, Grok, omp:**

| Host | Register marketplace | First command |
|------|----------------------|---------------|
| Claude Code | `/plugin marketplace add emgiezet/aisdlc` then `/plugin install sdlc@aisdlc` | `/sdlc:init` |
| Codex | `codex plugin marketplace add <path>` then install sdlc in the Plugins Directory | `$init` |
| Grok | add `path` to `~/.grok/config.toml` under `[[marketplace.sources]]`, then install from `/plugins` | `/init` |
| omp | `omp plugin marketplace add <path>` then `omp plugin install sdlc@aisdlc` | `/sdlc:init` |

See `install.sh` (or run it) for the exact per-host steps.

**Queue runner (omp or Claude Code):** run this from the root of your aisdlc checkout.
If you already have `aisdlc` on your `PATH`, see [Update the CLI symlink](#update-the-cli-symlink).

```bash
mkdir -p "$HOME/.local/bin"
ln -s "$PWD/plugins/sdlc/bin/aisdlc" "$HOME/.local/bin/aisdlc"
```

To use the independent [Slop Guard repository](https://github.com/emgiezet/slopguard)
in queued sessions:

```bash
git clone https://github.com/emgiezet/slopguard.git ~/.local/share/slopguard
SLOPGUARD_PLUGIN_DIR="$HOME/.local/share/slopguard" aisdlc run
```

The directory must contain `bin/slopguard` and `.claude-plugin/plugin.json`.
Without an override, Claude phases keep an enabled marketplace Slop Guard
installation (and its plugin data); otherwise the runner loads the bundled
sibling inline. Omp phases load the selected directory explicitly. An invalid
override stops the phase before the model starts. A PyPI CLI installation
alone does not enable agent hooks.

For an immediate `slopguard` shell command, run
`uv tool install aisdlc-guard`. From the target project's root, run
`CLAUDE_PLUGIN_OPTION_ALLOW_NETWORK=true slopguard deps-check` to query registries;
without that flag, dependency checks make no network requests.

Requires `git` ≥ 2.31, `jq`, `flock`, and `omp` or `claude` for the queue runner. `gh` is only
for the `github` tracker; without it `/sdlc:init` selects the file-backed `local` provider.

### 🔐 Credentials for the queue runner

`aisdlc run` shells out to `omp -p` or `claude -p`. By default (`runtime: auto`) `aisdlc add`
picks the first one installed, omp before claude, and stores it on the task; pin one with
`--runtime omp|claude`, `"runtime"` in `.aisdlc/config.json`, or `AISDLC_RUNTIME` — `claude` for
a CI stage, for example. It sets no credentials
of its own — whatever authenticates that CLI authenticates the queue. An API key is one option of four, not a requirement:

| Option | How | Billed against |
|---|---|---|
| Pro / Max subscription | `claude setup-token` on a machine with a browser, then export the `CLAUDE_CODE_OAUTH_TOKEN` it prints (valid one year) | your plan's message limits |
| API key | `ANTHROPIC_API_KEY` | per token, Console |
| Cloud provider | `CLAUDE_CODE_USE_BEDROCK=1` (or Vertex / Foundry) plus that cloud's credentials | your AWS / GCP / Azure bill |
| LLM gateway | `ANTHROPIC_BASE_URL` at your proxy, `ANTHROPIC_AUTH_TOKEN` for it | wherever the gateway routes |

Two things to know before picking the subscription route:

- **`ANTHROPIC_API_KEY` wins if it is set.** A key in the environment forces Console billing and
  bypasses the subscription identity, so the runner host must not export one.
- **Cost accounting goes quiet.** The queue reads `total_cost_usd` from each phase and enforces
  `--max-budget-usd`. A subscription reports no per-token cost, so `/sdlc:retro` will rank every
  task at `$0` and the spend cap stops being the real ceiling — your plan's rate window is. The
  `num_turns == 0` check still catches a phase that never ran, so a silent no-op cannot pass as
  success.

Details per option: [Claude Code deployment](https://code.claude.com/docs/en/third-party-integrations),
[Pro/Max with Claude Code](https://support.claude.com/en/articles/11145838-use-claude-code-with-your-pro-or-max-plan).

Then, once per repository, in an interactive session:

| Host | Command | What it writes |
|------|---------|----------------|
| Claude Code | `/sdlc:init` | `CLAUDE.md`, `AGENTS.md`, `.claude/playbooks/`, `.claude/rules/`, `.claude/sdlc.md` |
| Codex | `$init` | same |
| Grok | `/init` | same |
| omp | `/sdlc:init` | same |

Then ship something (Claude Code syntax shown; substitute `$spec`/`$implement` on Codex, `/spec`/`/implement` on Grok; omp uses the same `/sdlc:<command>` syntax as Claude):

```
/sdlc:spec ABC-123            → specs/ABC-123/spec.md, status: draft
   ↓ you read it, flip status: approved, commit         ← the only approval point
aisdlc add ABC-123 && aisdlc run    ← queue runner: omp or Claude Code, auto-detected
```

## 🔄 Update

Two halves, updated separately: **the harness** — commands, skills, templates — and **the setup
`/sdlc:init` generated inside your repository**.

| Installed with | Update the harness with |
|---|---|
| `npx skills add` | `npx skills update` |
| Claude Code | `/plugin update sdlc@aisdlc` |
| Codex | `codex plugin marketplace upgrade` for a git source; `git -C <checkout> pull` for a local path |
| Grok | `git -C <checkout> pull`, then reinstall from `/plugins` |
| omp | [Refresh the marketplace and upgrade the installed plugins](#upgrade-omp-plugins) |

### Upgrade omp plugins

Run `omp plugin marketplace list` to find the `aisdlc` source and `omp plugin list` to see
which plugins you installed. A local marketplace reads files from the listed directory.
Upgrading the plugin alone can leave you on an old version if that checkout is out of date.

- **Same directory:** for a clean checkout tracking `main`, run `git -C /path/to/aisdlc pull --ff-only`.
  Then run `omp plugin marketplace update aisdlc`. For a remote marketplace, just run the latter.
- **New directory or pinned release:** if the source is a working branch or a previous release
  tag, leave it alone. Choose a [release tag](https://github.com/emgiezet/aisdlc/releases/latest)
  and clone it into a fresh directory. Keep the old path handy in case you need to restore it.

```bash
tag=v0.20.1  # example; use the tag you want
root="${XDG_DATA_HOME:-$HOME/.local/share}/aisdlc/releases/$tag"
git clone --depth 1 --branch "$tag" https://github.com/emgiezet/aisdlc.git "$root"
```

Only after the clone succeeds, switch the existing `aisdlc` registration. Omp won't accept
two sources with the same name. Removing the registration leaves installed plugins in place.
If adding the new source fails, add the old path back before continuing.

```bash
omp plugin marketplace remove aisdlc && omp plugin marketplace add "$root"
```

For either route, upgrade each installed plugin. Skip the second command if you don't use
`slop-guard@aisdlc`. The plugins have independent versions. This does not update the separate
`slopguard` CLI installed with `uv`.

```bash
omp plugin upgrade sdlc@aisdlc
omp plugin upgrade slop-guard@aisdlc
omp plugin list
```

**Restart omp** to load the updated commands, skills and hooks. Compare both installed versions
with the release notes. The `aisdlc` executable on your `PATH` may still point elsewhere.

### Update the CLI symlink

If your checkout moved, set `root` to its new absolute path (the tagged clone above already
sets it). Check `command -v aisdlc` first. For the quickstart layout, update only an existing
symlink, never a package-managed executable:

```bash
cli="$HOME/.local/bin/aisdlc"
if [ -L "$cli" ] && [ -n "${root:-}" ] && [ -x "$root/plugins/sdlc/bin/aisdlc" ]; then
  ln -sfn "$root/plugins/sdlc/bin/aisdlc" "$cli"
fi
command -v aisdlc
aisdlc version --check
```

If the version is still old, check which directory comes first on `PATH`. `aisdlc version --check`
compares the runner with the marketplace manifest on GitHub, not with omp's plugin cache.
Offline it still prints the local version. `/sdlc:update` makes the same check and continues
with the installed plugin even if GitHub is unreachable.

### Update each project

No plugin manager touches your router, playbooks, rules, profile or descriptors — a silent rewrite
of your agent configuration is precisely what you do not want. The price of that guarantee is
drift: a descriptor generated months ago has no `### attach-image-evidence`, and the first command
that names it fails mid-run. `/sdlc:update` closes that gap, in the repo, after the harness update:

```
/sdlc:update            # proposes each change, one file at a time
/sdlc:update --check    # report only, writes nothing
/sdlc:update --yes      # apply without the per-file questions
```

| Re-synced — the machine-readable contract | Reported only — yours to change |
|---|---|
| Descriptor operations missing from `.claude/trackers/*.md` and `.claude/browsers/*.md`, copied byte-for-byte; bodies already there are never rewritten, local extras never deleted | Router rows in `CLAUDE.md` naming a missing file or an `/sdlc:` command the installed plugin lacks |
| Profile fields new in `.claude/sdlc.md`, added with their default and comment; an answered field is never overwritten | Playbook templates this version ships that your router has no row for |
| `.aisdlc/config.json` keys the queue runner reads, added with defaults; existing values left alone | Line budgets (`CLAUDE.md` ≤ 90, playbooks and rules ≤ 70) and rules whose `paths:` now match nothing |
| Pipeline labels under `github`, the specs directories, the `.aisdlc/` exclude | |

It finishes by running the descriptor's **auth-check** and stamping `harness_version` into
`.aisdlc/config.json` — the version the next `/sdlc:update` measures drift against. Setups written
before stamping existed report `unrecorded` and are checked in full.

## 🔁 The pipeline

Three ways in: an idea (`/sdlc:brainstorm`, `/sdlc:discover`), a ticket (`/sdlc:spec`), or a bug
report (`/sdlc:fix-issue`). All of them converge on the same unattended chain and the same review
pass, and all of them stop at a draft PR that a person merges with `/sdlc:merge`.

```mermaid
flowchart LR
    idea["idea"] --> brainstorm["/sdlc:brainstorm<br/>/sdlc:discover"]
    brainstorm -. "brief" .-> spec
    ticket["ticket"] --> spec["/sdlc:spec"]
    spec --> mockup["/sdlc:mockup"]
    mockup --> approve{"human:<br/>status: approved"}
    issue["bug issue<br/>labelled bug"] --> triage["/sdlc:triage"]
    triage --> rootcause["/sdlc:root-cause"]
    approve --> implement["/sdlc:implement"]
    rootcause --> implement
    implement --> qa["/sdlc:qa"]
    qa --> ship["/sdlc:ship<br/>draft PR · label review"]
    ship --> review["/sdlc:review"]
    review -- "CHANGES_REQUESTED" --> fixpr["/sdlc:fix-pr<br/>/sdlc:continue"]
    fixpr --> review
    review -- "APPROVED · merge-ready" --> merge{"human:<br/>/sdlc:merge"}
    merge --> housekeeping["/sdlc:close-fixed<br/>/sdlc:changelog<br/>/sdlc:retro"]
```

Every PR-producing command ends with a `PR: #<n> (<url>)` line the next command consumes; every
command that acts on an issue or PR claims it first (assignee + `in-progress` + a 🤖 comment) so
two agents never build the same branch. The queue runs the chain phase by phase, each in a fresh
context: `implement → qa → scope-check → verify → ship → review`, or `triage → root-cause →
implement → …` for an issue. `scope-check` and `verify` run no model: `scope-check` classifies
changed files against the spec scope, measures review surface against the change budget, and —
when `lizard` is on the runner PATH — measures structural erosion (SlopCodeBench v2) to catch
functions that grew past CC 10 or CC 25; `verify` runs the
`.aisdlc/config.json` `verify` commands on the final commit (none configured is a FAIL), checks
every spec `UC-<n>` is named by a changed test and that no test was deleted or switched off (a
deletion retired in `.claude/retired-tests` on the base passes), and ship does not run without its PASS.

`/sdlc:init` uses the installed `bin/verify-config --write .` helper to set `verify` from the
profile's all-in-one command or the stack checks. It splits multi-command cells, ignoring
placeholders and annotations; no discovered commands means `[]` and a queue-blocking warning.
For existing projects, `/sdlc:update` shows the helper's read-only proposal before approval.
The helper is the only config writer in init/update: `--defaults '<JSON>'` adds absent settings,
and `--stamp '<version>'` updates the version only after a complete, successful update.
A present `verify` value is preserved byte-for-byte, even `[]`, while adding other defaults
or changing the version. `--check` never writes, and failed or incomplete updates never stamp.
If your phases include `verify`, `aisdlc add` requires a non-empty array of commands before
claiming an issue or scoring a spec, even with `--no-pr` or `--force`; refusal exits 78.
Phase lists accept commas and whitespace (including tabs and newlines); empty lists are refused.
`--no-pr` removes only ship and review, keeping scope-check and verify when selected.

### Why it holds together

- **The spec replaces the plan gate.** `/sdlc:implement` never asks a question: it resolves
  ambiguity from the spec and the codebase, or stops and writes `BLOCKED.md`. Nothing runs until a
  human sets `status: approved` — or, for a bug, labels the issue `bug`, which `/sdlc:triage`
  records as the approval in the spec it generates.
- **Tests are the safety net, so they are dense.** Every `UC-<n>` gets a test carrying its id, which
  makes spec coverage a `grep`. A `Stop` hook blocks any session that deleted or skipped a test; a
  `PreToolUse` hook blocks force pushes and `--no-verify`.
- **QA and review run before a human does.** `auto-qa` re-derives the use cases from the spec
  *before* reading the code; `code-reviewer` reads the spec before the diff. `PASS`/`GAPS` is the
  first line of the PR; `APPROVED`/`CHANGES_REQUESTED` sets its label.
- **Merging stays human.** Automated `APPROVED` is a comment, not a formal approval.
  `/sdlc:merge` asks you to [confirm the PR and SHA](docs/ai-sdlc.md#confirming-a-merge)
  in a system dialog using your existing account. The queue never merges.
- **Cost is bounded and recorded.** A per-phase spend cap, the actual cost in each task's record,
  and `/sdlc:retro` to rank what the harness cost, by cause.
- **Evidence survives.** Every terminal task is archived locally before its worktree is removed:
  phase logs (redacted), spec artefacts, and a `manifest.json` with per-file sha256 checksums.
  Archive root: `$AISDLC_ARCHIVE` or `~/.local/share/aisdlc/archive`. Set `AISDLC_ARCHIVE=off`
  to disable. Details: [`docs/ai-sdlc.md` → Archive](docs/ai-sdlc.md#archive).


## 📦 Catalog

[Review and QA materials](docs/ai-sdlc.md#review-and-qa-materials) come from the installed plugin,
not a `skills/` copy in the PR. Missing rules or an invalid review outcome block approval and
keep the worktree. Only an explicit final `Verdict: APPROVED` passes the queue's review gate.
On `--runtime omp`, [cross-model review](docs/ai-sdlc.md#cross-model-review-in-the-omp-queue)
also requires a reviewer outside every model family that helped implement the change.
The queue limits fallbacks to independent models for that review only.

### 🤖 Queueable commands

Run unattended by `aisdlc run`, or by hand. They claim their work, act in an isolated worktree,
never ask, and end with a verdict and a chain marker.

| Command | What it does |
|---|---|
| `/sdlc:implement <T>` | Refuses anything not `approved`; one playbook; a test carrying each `UC-<n>` before its code; full CI matrix; `BLOCKED.md` rather than a broken finish. |
| `/sdlc:qa <T>` | Independent verification: use cases re-derived from the spec, gaps closed, a browser pass with screenshots for UI use cases when a browser is configured, `qa-report.md` with `PASS`/`GAPS`. |
| `/sdlc:ship <T> [--docs]` | Draft PR with the verdict and riskiest changes up front, a visual Change map (mermaid module graph + before/after UC table), QA report as a comment, label `review`. `--docs` ships a documentation-only branch without a spec. |
| `/sdlc:review <pr#> [--autofix] [--adversarial]` | Spec-first review in an isolated worktree: blocker/major/minor/nit, `APPROVED` or `CHANGES_REQUESTED`, pipeline label. `--adversarial` (or profile `review-adversarial: true`) adds a [fresh, commit-first pass](docs/ai-sdlc.md#independent-review-passes) without shared reviewer memory. The stricter verdict wins. Autofix uses new commits only. |
| `/sdlc:fix-pr <pr#> [--ci-only]` | Drives one PR to `merge-ready`: base merge, review + autofix, CI stabilisation that classifies each red check (`real-bug` / `test-bug` / `flake` / `infra`) and never weakens one. |
| `/sdlc:continue <T\|pr#>` | Resumes a `BLOCKED.md`, a `changes-requested` review, or a PR with no plan, then re-runs implement → qa. |
| `/sdlc:autopilot <pr#> [--allow-merge]` | Diagnoses and repairs a PR. Stops at `merge-ready`; the flag asks for confirmation before approval and squash. |
| `/sdlc:review-prs` | Sweeps every unreviewed open PR, newest first, claim-aware. |
| `/sdlc:triage <n>` · `/sdlc:root-cause <n>` | Read-only: is the bug real and unfixed (`NO_ACTION_NEEDED` / `BUG` / `FEATURE`); writes the bugfix spec from Expected/Actual; locates the minimal change surface. |
| `/sdlc:fix-issue <n>` | The whole bug chain under one claim lock: triage → root-cause → implement → qa → ship → review. |
| `/sdlc:followup <pr#>` · `/sdlc:close-fixed` · `/sdlc:changelog` | A review nit into a tracked issue; the post-merge issue sweep; a changelog entry shipped as a docs PR. |

### 🧑‍💻 Interactive commands

They ask questions, act once, and hand control back.

| Command | What it does |
|---|---|
| `/sdlc:init [--discovery]` | The one-per-repo setup described above. |
| `/sdlc:update [--check] [--yes]` | After a harness update: adds descriptor operations, profile fields and runner config keys that are new, reports drift in the router, playbooks and rules, stamps `harness_version`. Never rewrites an answer you gave. |
| `/sdlc:slopguard-setup [--check]` | Offered at the end of `/sdlc:init`: installs the `slop-guard` plugin on this host, lets it detect the repo's stacks, installs the pinned linters and scanners those stacks need (`slopguard doctor --install`), and walks through enforcement mode, `.slopguard.json` stack overrides and which baseline linter configs to adopt. Installs nothing without a yes. |
| `/sdlc:spec <T>` | A ticket, URL, file or description → `specs/<T>/spec.md` with a use-case table; adds the negative cases the ticket forgot; leaves `status: draft`. |
| `/sdlc:decompose <T>` | Splits an oversized ticket, spec or brief into ordered, independently shippable slices that each fit one PR — estimates the change surface, picks the seam (walking skeleton, vertical, seam-first, expand/contract, mechanical), writes one draft spec per slice with its own change budget. `/sdlc:spec` calls it when its own estimate is over budget. |
| `/sdlc:mockup <T>` | A clickable single-file mockup of the spec's UI use cases, including empty, loading, error and denied states. |
| `/sdlc:arch-review <EPIC\|path>` | Grades a planned architecture against its numbers: elicits the traffic profile, availability tier and RPO/RTO one question at a time, checks topology and dependency chain against what the tier forces, verdict `SOUND`/`GAPS`. |
| `/sdlc:brainstorm` · `/sdlc:discover` · `/sdlc:synthetic-users` · `/sdlc:backlog` | Discovery before a spec exists: one question at a time, evidence-tagged product briefs, synthetic panels that never count as evidence, epics and stories filed through `/sdlc:issue`. |
| `/sdlc:chart <destination\|slug>` | An effort too large for one session becomes a decision map: an agreed destination, one tracker ticket per open decision (grilling, prototype, research, task), and the fog ahead. Resolves one ticket per session; a `guard` hook blocks building while the map is open. Hands a cleared map to `/sdlc:spec`. |
| `/sdlc:ux-shape` · `/sdlc:ux-setup` · `/sdlc:ux-review <pr#>` | A UX direction before the mockup; the repo's design contract as a path-scoped rule; a PR's UI reviewed against it in a real browser. |
| `/sdlc:issue "<brief>" \| <n> [--normalize] [--all]` | File a deduped, structured issue, or bring existing ones up to the template. |
| `/sdlc:merge <pr#>` · `/sdlc:merge-buddy` | The human's merge — refused unless `merge-ready`, green, conflict-free, no blocking `GAPS`; a read-only report of what can merge now. |
| `/sdlc:test-env` · `/sdlc:integration-tests <T>` | Boot the app portably and reuse it warm; write E2E tests against the running app with real locators. |
| `/sdlc:verify-map` | The repo's committed answer to "how do I drive this app": launch, doctor, drive, evidence, cleanup, plus one file per user-facing feature. Creates it by driving the app once; audits it against source and a live pass when it already exists. QA reads it instead of improvising. |
| `/sdlc:retro [--since]` | Classify finished runs, rank causes by cost and wall-clock, map each to the harness file that owns it. |

### 🧠 Skills

Installable on their own with `npx skills add emgiezet/aisdlc --skill <name>`.

| Skill | What it provides |
|---|---|
| `spec-authoring` | The spec format: fixed sections plus a table of atomic, observably-testable criteria with stable ids. Sizing, anti-patterns, readiness checklist. |
| `dense-testing` | Density floors per changed symbol, `UC-<n>` ids in test names, assert-on-observable-behaviour, the non-negotiables the guard hook enforces. |
| `task-router` | The three-tier instruction hierarchy — router, task-scoped playbooks, path-scoped rules — with line budgets and how to diagnose a router that loads the wrong file. |
| `code-review` | Severity scale, the verdict rule, the review checklist, the five lenses of a specification review. |
| `architecture-review` | Availability tiers 99.5 → 99.999 with the downtime, topology, deploy strategy and RPO/RTO each forces; dependency-chain arithmetic; traffic-profile rules; the `Non-functional targets` block. |
| `pipeline-contracts` | The vocabulary every command shares: descriptors and their operations, chain markers, verdict tokens, the claim lock, pipeline labels, the bugfix approval rule. |
| `discovery` | Brief and product-brief formats, evidence tags that never upgrade, the Definition of Ready. |
| `harness-eval` | Measuring the harness on a cheap model, and a table from each failure symptom to the instruction file that caused it. |
| `rest-api-design` | Resource naming, status-code selection, one error envelope per API, bounded pagination, idempotency, and the breaking-change table for an HTTP surface. |
| `graphql-api-design` | Nullability as a contract, mutation input/payload shape, Relay connections, the N+1 rule, where a domain error belongs, and the breaking-change table for a schema. |
| `security-review` | The reviewer's lens for security findings: trust boundaries, ten review lenses covering authentication through supply-chain, evidence rules for what counts as a finding, and the auth-change checklist. |
| `agent-orchestration` | The seven shapes for arranging agents — single, pipeline, fan-out, orchestrator/worker, handoff, debate, swarm — the control each one needs, the budgets, and the deterministic backbone that keeps the decision in code rather than in the model. |
| `fleet-loop` | Running `aisdlc loop` from a session — the tracker as the work queue: which binary, the pre-flight checks, what the runner decides (approval label, claim, already-built) and what stays human. |

Plus the `auto-qa` and `code-reviewer` agents, the `sdlc-scribe` collector that runs only when
`model_roles` is set, the `guard` hook, `bin/aisdlc`, and the shipped
descriptors: trackers `github` and `local`, browsers `playwright` and `agent-browser`.

## 👥 Workflows by role

Same pipeline, different entry points. Each role runs one or two commands; the chain does the rest.

### 📋 Product / analyst

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:discover --mode client "benefits portal"` | context gate over your research folder, interview rounds, a skeptic subagent | `specs/briefs/product-brief.md` with every claim tagged `[EVIDENCE]`, `[ASSUMPTION]` or `[SYNTHETIC]` |
| `/sdlc:brainstorm "should we add bulk archive?"` | one question at a time, a challenger subagent | a `Next:` routing line and a brief the pipeline can run with |
| `/sdlc:backlog specs/briefs/product-brief.md` | readiness check, `/sdlc:issue` per node | epics, stories with acceptance criteria and tasks in the tracker — after you have seen the tree |
| `/sdlc:issue "checkout total ignores discount"` | dedupe, six-section template | one well-formed, labelled issue |

### 🏛️ Architect

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:arch-review specs/EPIC-1/arch.md` | tier table, dependency arithmetic, the targets block written into your doc | `arch-review.md`: chain math vs stated tier, findings with the smallest fix each, `SOUND`/`GAPS` |

### 🎨 Designer

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:ux-shape "quick-add for the people list"` | states, riskiest assumption | a decided direction before anything is drawn |
| `/sdlc:mockup ABC-123` | the spec's UI use cases | a clickable single-file mockup to validate with whoever asked |
| `/sdlc:ux-setup` once, then `/sdlc:ux-review 123` | design contract as a rule; the browser descriptor | a UI review judged against your own design system, with screenshots |

### 👩‍💻 Developer

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:spec ABC-123` → approve → `aisdlc add ABC-123` | implement → qa → ship → review, worktree per task | a reviewed draft PR with its verdict on the first line |
| `/sdlc:fix-issue 42` or `aisdlc add --issue 42` | triage → root-cause → implement → qa → ship → review, one claim lock | a bug-fix PR with regression tests carrying `GH-42` |
| `aisdlc loop --interval 900` | pull the oldest unclaimed `bug` issue → the same chain → repeat | PRs for every approved bug, unattended; the `fleet-loop` skill runs it from a session |
| `/sdlc:continue ABC-123` | `BLOCKED.md` or review findings → plan → implement → qa | a stalled branch finished |

### 🧪 QA

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:test-env` | boot discovery, portable `up.sh`/`down.sh`, health check | a warm, reusable running app |
| `/sdlc:qa ABC-123` | `auto-qa`, the browser descriptor for UI use cases | `qa-report.md` with a UC×test matrix and a screenshot per UI use case |
| `/sdlc:verify-map` | repo interview, one proving drive, source + live audit | `.claude/verify/<app>.md` and a feature map QA drives instead of guessing |
| `/sdlc:integration-tests ABC-123` | DOM exploration, real locators | E2E tests named by use case, with artefact-based failure diagnosis |

### 🚀 Release manager

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:merge-buddy` | labels, reviews, checks, mergeability | what can merge now, what is close and why not |
| `/sdlc:fix-pr 123` | review + autofix, CI stabilisation | one PR driven to `merge-ready`, never merged |
| `/sdlc:merge 123 --followup "…"` | the four gates, squash-merge | the PR merged, or one line saying which gate refused |
| `/sdlc:close-fixed` · `/sdlc:changelog` | tracker sweep; `/sdlc:ship --docs` | issues closed, a changelog PR |

### 🔧 Harness owner

| ▶️ You run | ⚙️ Runs inside | 🎁 You get |
|---|---|---|
| `/sdlc:retro --since 2026-09-01` | `jq` over every task record | causes ranked by `$` and wall-clock, each mapped to the playbook, rule or spec format that owns it |
| `make harness-eval MODEL=haiku` | the sandbox, the queue, the scorer | proof the pipeline works on the cheap model — or the instruction file that broke it |

## 🧰 Works with any stack

Nothing here assumes a language or a product. The stacks, the exact verification commands, the
tracker, the browser, the labels and the artefact paths all come from one committed file,
`.claude/sdlc.md`, written by `/sdlc:init`:

```markdown
- **Specs live in:** `specs/`
- **Pull request label:** `ai-sdlc`
- **Kind:** `github`
- **Tracker descriptor:** `.claude/trackers/github.md`
- **Pipeline labels:** `review`, `changes-requested`, `merge-ready`, `blocked`
- **Browser descriptor:** `.claude/browsers/playwright.md`

| Stack | Paths | Lint / format | Types / static | Tests |
|-------|-------|---------------|----------------|-------|
| go | `services/**` | `gofmt -l .` | `go vet ./...` | `go test -race ./...` |
```

A Rust repo puts `cargo clippy` and `cargo test` in the table; a Go repo `go test ./...`. Commands
run whatever the table says and treat a second failure of the same command as a hard stop.

## 🎨 Make it yours

- **Your router, your playbooks, your rules** — `/sdlc:init` derives them from the repository and
  never overwrites what exists. The `task-router` skill covers how to keep them small.
- **Tracker descriptor** — no command calls `gh`. Commands name operations (**get-pr**,
  **create-pr**, **claim** …) and `.claude/trackers/<kind>.md` says how each runs. Edit it, or
  write a new one from [`TEMPLATE.md`](plugins/sdlc/templates/trackers/TEMPLATE.md) for Linear,
  Jira, or anything with a CLI. `local` is file-backed and needs no network.
- **Browser descriptor** — the same shape for `playwright` and `agent-browser`; QA and UX review
  never name a provider.
- **A policy overlay, not a fork** — organisation rules install as a second plugin beside this one.
  [`docs/overlay-contract.md`](docs/overlay-contract.md) states what an overlay may rely on.
- **Per-phase model roles** — the optional `model_roles` key in `.aisdlc/config.json` routes queue
  phases to different models without editing any agent file: `smol` for `scope-check` and `ship`,
  `default` for `implement` and `qa`, `slow` for `review` and `root-cause`. Resolution is
  snapshotted at `aisdlc add`, so a config edit never changes a queued task. The same key makes
  `/sdlc:close-fixed`, `/sdlc:merge-buddy` and `/sdlc:changelog` hand their bulk tracker reads to
  the cheap `sdlc-scribe` agent. Absent key, nothing changes.


## 🛡️ Slop Guard — project configuration

Slop Guard ships with sensible defaults but three files let you tune it without forking.

**`.slopguard.json`** (already shipped) declares which technology stacks the guard covers and,
in a monorepo, which paths belong to which stack. If the file is absent, the guard detects
stacks automatically. See [`plugins/slop-guard/docs/recommended-project-settings.json`](plugins/slop-guard/docs/recommended-project-settings.json)
for the full snippet to add to `.claude/settings.json`.

**`.slopguard/mapping/<tool>.yaml`** — retune or extend rules for tools Slop Guard already runs.
The format is identical to the plugin's own `rules/mapping/<tool>.yaml`; a project entry patches
the plugin entry field by field. Lowering a severity is allowed: silencing a noisy rule is a
legitimate project decision, and the plugin counts and reports every downgrade so it is never
silent. Example — promote one SQLFluff rule and demote another:

```yaml
rules:
  AM04:
    ap_id: AP-SQL-MAINT-002
    severity: warn
    category: maintainability
    cwe: ""
  S608:
    severity: error
```

**`.slopguard/tools/<name>.yaml`** — bring a linter the plugin does not pin. Complete working
example for SQLFluff:

```yaml
name: sqlfluff
tier: fast
match:
  globs: ["**/*.sql"]
  stacks: [sql]
resolve:
  project: [".venv/bin/sqlfluff", "vendor/bin/sqlfluff"]
  path_sha256: "9f2c…"          # sha256 of the PATH binary, if used
run:
  args: ["lint", "--format", "json", "{file}"]
  timeout: 8
parse:
  format: json
  jq: '.[] | .violations[]? | {rule: .code, line: .line_no, message: .description}'
```

**Trust model.** The plugin runs only a binary your project already installs (via
`resolve.project`, a path relative to the repo root) or one whose sha256 you declared in
`resolve.path_sha256`. It never installs a descriptor's tool itself — a missing binary is
skipped with a note, exactly like any built-in tool that is not on the machine. Every file
under `.slopguard/` requires human approval to change (the `pre-write` hook asks, same as
`.slopguard.json`).

**When to fork instead.** If you want a tool tested and maintained in the plugin itself — with
pinned fixture tests and a sha256 in `tools/tools.lock.json` — open a PR to the plugin rather
than adding a project descriptor. Descriptors are for tools upstream will never pin permanently.

**Descriptors the plugin ships ready-made.** `mypy` and `pylint` resolve imports through the
project's own interpreter, so a plugin-installed copy would report errors that do not exist.
They are shipped as descriptor templates instead — adopt one and it runs from your virtualenv,
or stays absent if you do not have it:

```bash
slopguard adopt-config mypy      # writes .slopguard/tools/mypy.yaml
slopguard adopt-config pylint    # writes .slopguard/tools/pylint.yaml
```

Pylint symbols that name a catalog anti-pattern arrive with its id and severity
(`bare-except` → AP-PY-MAINT-001, `eval-used` → AP-PY-SEC-007); the rest report as plain
findings. `slopguard adopt-config` with no argument lists both the baseline configs and the
descriptors your project has not adopted yet.

**Which tools your project is asked for.** Slop Guard only reports and installs the tools your
detected stacks can use, plus a small core set (`jq`, `betterleaks`, `shellcheck`). A Python
repository is never told it is missing PHPStan. `slopguard doctor` shows the scope it applied;
`slopguard doctor --all` reports every pinned tool regardless of stack.

**Linter configuration and what the guard reports.** When your project has its own linter
configuration (a `ruff.toml`, `.golangci.yml`, `eslint.config.*`, and so on), Slop Guard runs
that tool with your config and reports everything it finds — style, performance, maintainability,
and security. When no project config exists, the guard runs the tool with the plugin's baseline
example but reports **only security findings** and stays out of your style decisions; that is the
security overlay. Adopt a baseline config to opt in to full reporting for that tool:

```bash
slopguard adopt-config ruff        # copies configs/baseline/ruff.toml into your repo
```

The `config_source` plugin option changes the fallback behaviour globally: `overlay` (default) —
security only; `full` — all findings; `project-only` — skip the tool entirely when no project
config exists.

### What runs and when

Slop Guard wraps every edit in three layers, each at a different cost point:

**Fast tier — on every write, in the foreground (p95 < 2 s)**

Synchronous `PostToolUse` hook. Runs immediately after each file write or edit. Returns findings
to the agent before it continues. Wired tools: Ruff (Python), ESLint without type-info (JS/TS),
hadolint (Dockerfile), kube-linter (Kubernetes YAML), zizmor (GitHub Actions). Findings are
filtered to the changed lines only — existing problems in unchanged code are not re-reported every
turn. A missing tool is skipped silently with a one-time session note; it never blocks the write.

**Medium tier — after the edit batch, in the background (< 60 s)**

Async `PostToolUse` hook with `asyncRewake`. Starts after the fast hook; the agent continues
working while it runs. Only wakes the agent back if it finds new problems at `error` severity or
above — warnings and info go to the next session summary, not a mid-task interruption. Wired tools:
PHPStan (PHP), golangci-lint with `--new-from-rev` (Go), ESLint with type-info (JS/TS), tflint
(Terraform), Checkov per-file (IaC), Opengrep with the plugin's own rules (all stacks), and jscpd
directory-scoped (duplication, all code stacks). Each
tool runs only for the stack detected in the session. A three-second debounce collapses a batch of
rapid edits into one run.

**Slow tier — at turn end, in the Stop gate (< 5 min)**

`Stop` hook. Runs before the agent declares the turn complete. Covers analysis that is too expensive
for per-file runs: Psalm taint-analysis (PHP dataflow), Checkov on the whole changed directory
(IaC), and a Betterleaks scan of the full session diff. It also re-runs `slopguard deps-check` if
any dependency manifest changed, and reports (never blocks) if framework files were edited without
a Context7 documentation lookup in the session.

### Stop gate and enforcement modes

The Stop gate holds the agent on the current turn until every blocker in changed code is resolved.
It has three modes, set via the `enforcement_mode` plugin option or `.slopguard.json`:

| Mode | Blockers | Errors | Warnings |
|---|---|---|---|
| `advisory` | `additionalContext` only, never blocks | `additionalContext` only | `additionalContext` |
| `balanced` (default) | blocks turn end | `additionalContext` in Stop | `additionalContext` |
| `strict` | blocks turn end | blocks turn end | `additionalContext` |

Loop protection: the same blocker in the same file can hold the agent at most twice in a row.
After that it is downgraded to a warning and a message is shown to the user — so a genuinely
unresolvable issue never spins the agent indefinitely.

To turn the Stop gate off for a project, set `stop_gate: false` in `.slopguard.json` or in the
plugin options dialog.

### Prevention skills

Slop Guard ships language-specific prevention skills with the highest-impact anti-patterns:
blockers first, then performance, then maintainability. Hosts discover these skills by their
portable descriptions, not by path globs. Independently, the `pre-write` hook adds first-edit
guidance for supported languages.

| Skill | Relevant files or work |
|---|---|
| `php-antipatterns` | `*.php`, `*.blade.php` |
| `go-antipatterns` | `*.go` |
| `python-antipatterns` | `*.py` |
| `ts-react-antipatterns` | `*.ts`, `*.tsx` |
| `node-antipatterns` | `*.js`, `*.mjs`, `*.cjs` |
| `sql-antipatterns` | `*.sql` |
| `iac-antipatterns` | `*.tf`, `*.yaml`, `*.yml`, `Dockerfile` (IaC context) |
| `auth-antipatterns` | auth, login, session, token, password and OAuth paths — AP-AUTH-001 through AP-AUTH-011 |
| `agent-discipline` | General agent work |

`auth-antipatterns` is the one catalogue that is not a language: token entropy, reset-token storage
and TTL, password hashing, session rotation and invalidation, JWT verification, re-authentication
before a credential change, rate limits, account enumeration, OAuth2 state and PKCE, OTP attempt
limits. The review-time counterpart is the `security-review` skill.

Two always-on rules are deliberately narrow, because a factory that ships daily cannot answer a
prompt per edit. **AP-AGENT-002** asks only when a required *test* gate is weakened — a coverage
threshold that drops or disappears, a test step removed from CI or told to fail open, or an edit to
slop-guard's own configuration; linter and type-checker thresholds are recorded as context instead.
**AP-AGENT-004** always blocks `curl | sh`, global installs and lifecycle-script overrides, but a
routine dependency add proceeds with a note — it asks only when the package name resembles a popular
one. Pinning and licence review stay with `slopguard deps-check` at the stop gate (AP-AGENT-009).

Both session banners shrink once they have been read. The ten always-on rules print in full the
first time a repository starts a session and become a one-line pointer afterwards
(`SLOPGUARD_DIGEST=full` forces the long form back); the AI SDLC pipeline banner collapses to four
lines as soon as `CLAUDE.md` and `.claude/sdlc.md` exist, and stays long only for a repository that
still has to run `/sdlc:init`.

Tier-2 stacks (JVM, C#, Ruby, Rust) load their own skills with Opengrep-backed detection but no
type-analysis tools. `SessionStart` says which tier each detected stack runs at, so silence from
the detector is never mistaken for a clean codebase.

The `/slop-guard:secure-review` command runs a read-only security-reviewer subagent over the
current session's changed files. It cannot write or edit — it only reports.

The `/slop-guard:deslop <path>` command runs an editing subagent over a file or directory,
removing duplicate blocks and dead code flagged by jscpd and the linters. Without a test command
it performs pure deletions only — it will not rename, reorder, or merge code. Supply
`--tests <cmd>` to allow structural refactoring; the agent confirms the command passes before
finishing. `--dry-run` lists what would be changed without writing anything.

## 🏷️ Labels and the merge gate

Every PR carries the profile label (`ai-sdlc`) plus exactly one pipeline label: `review` after
ship, `changes-requested` or `merge-ready` after review, `blocked` when a person has to decide.
`in-progress` marks a claim and disappears when the claim is released. There are no priority,
risk or QA-gate labels: the QA verdict is on the PR's first line, the review verdict is the label,
and `/sdlc:merge` reads both before it will merge anything.

## 🧪 Try it without risking a real repo

```bash
make sandbox                                     # hermetic Go + JavaScript repo in the temp dir
cd /tmp/aisdlc-sandbox && make verify            # baseline must be green
aisdlc add SBX-1 --repo /tmp/aisdlc-sandbox --model haiku --no-pr --plugin-dir
aisdlc run --repo /tmp/aisdlc-sandbox --once
aisdlc logs <id>                                 # read what it actually did
```

## 🛠️ Development

```bash
make validate       # manifests, required files, instruction budgets, shellcheck
make selftest       # 128 assertions over the queue runner, using a stub claude and a stub omp — no API calls
make eval-dry       # skill trigger sets, structural check only
make skill-triggers MODEL=haiku SKILL=task-router   # paid opt-in, ANTHROPIC_API_KEY; omit SKILL for all sets
evals/harness/skill-triggers.sh --classify <file>   # offline; keep <file>.manifest.json alongside the JSONL
make harness-eval MODEL=haiku [SCENARIO=go-endpoint]   # the real thing; costs money
make tool-integration              # real-binary parser tests; needs pinned toolchain (CI); skips per tool otherwise
```

Local Slop Guard catalogue validation (`make validate`) requires Python 3 with PyYAML 6.0.3.
Set `PYTHON` to the Python executable with that dependency installed if it is not `python3`.

`make selftest` is the one to run after touching `bin/aisdlc`. It exists because a real run once
found that `claude` consumes stdin, which silently ate the queue's phase list — the kind of defect
no amount of reading catches.

`main` requires a pull request, including for version changes. On a release
branch, run `make bump-patch`, `make bump-minor` or `make bump-major`; if the
bundled `plugins/slop-guard/` changed, run `make bump-slopguard` too. Open a PR
with the exact title `chore(release): vX.Y.Z`, verify its checks, then squash
merge it. After `Validate` succeeds on `main`,
[`.github/workflows/release.yml`](.github/workflows/release.yml) checks the
commit subject and all plugin manifest versions, tags that validated commit,
and publishes the GitHub release with generated notes. A superseded validation
run cannot tag an old commit. Rerunning a failed release keeps an existing
tag pointing at the same commit and only creates the missing GitHub release.

The independently published `aisdlc-guard` Python package is versioned and
released in its [own repository](https://github.com/emgiezet/slopguard);
changing only the `sdlc` runner does not bump the bundled `slop-guard` plugin.

The operating manual is [`docs/ai-sdlc.md`](docs/ai-sdlc.md); the specs this harness was built from
are under [`specs/`](specs/), written in its own format.

## Licence

MIT — copyright © 2026 [Max Małecki](https://mmx3.pl). Use it, fork it, ship it; keep the
copyright notice. See [`LICENSE`](LICENSE).
