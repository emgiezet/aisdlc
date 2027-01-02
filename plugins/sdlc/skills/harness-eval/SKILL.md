---
name: harness-eval
description: >
  Measure and tune the AI SDLC harness so the pipeline delivers on a cheap model — run
  scenario × model evals against the sandbox fixture, then fix the failing instruction rather
  than raising the model tier. Use when a task only works on the expensive model, when testing
  a playbook or rule change across models, when cost per generated pull request is climbing,
  when the same failure shows up in a second task or eval run, or when writing an eval scenario.
  For sessions that load every convention or an oversized CLAUDE.md that needs splitting into
  playbooks and rules, use task-router.
---

# Harness Eval

The economic argument for the whole pipeline: if a well-described harness lets Haiku or Sonnet
produce the same PR as Opus, mass code production becomes affordable and the team stops being
hostage to one provider's top model. If it only works on the best model, the harness is
carrying none of the weight — the model is.

So the eval question is never "is this model good enough". It is **"is our harness explicit
enough for a weaker model to follow"**. Every failure has a fix in a file we control.

## Running it

```bash
make harness-eval MODEL=haiku            # or: evals/harness/run.sh --model haiku
evals/harness/run.sh --model haiku,sonnet
evals/harness/run.sh --model haiku --scenario go-endpoint --keep
```

Each run: fresh sandbox copy of `evals/fixtures/sandbox` in the temp dir → the scenario's
approved spec → `aisdlc add` + `run --once` → assertions scored against the produced branch.
`--keep` leaves the sandbox in place so you can read what the agent actually did.

Every cell is appended to `evals/harness/results.jsonl` (committed, append-only) with the
`harness` digest of the instruction tree and the `inputs` digest of the scenario. The comparison
uses the last gradeable result on a **different** harness with the same scenario, model, input
digest and recorded runtime. `DELTA` shows the verdict change (`FAIL→PASS improved`,
`PASS→FAIL REGRESSED`), `same harness` when only reruns match, `new` when no comparable result
exists, or `—` when the current cell is ungradeable. A run with a missing or duplicated cell
reports nothing.

`Δ SECS` and `Δ COST` are signed current-minus-baseline differences. A cheaper or faster failure
is still a regression. Unknown spend displays as `n/a`, not `$0`; historical zeros without
recorded cost provenance are also unknown. Read the total with its known-cost count: `2/3` means
the sum covers only two results, not the whole run.

Acceptance bar for a harness change, counted over **graded** cells (the scorer reached a branch):
**Sonnet passes every scenario, Haiku passes all but one.** An ungradeable cell (`ERROR`, `—`
assertions: no task, no branch, pipeline not `done`) is never one of the allowed misses — fix
it and rerun. Below that bar, the harness is not ready — not the model.

## Diagnosing a failure

Work down this list. The answer is almost always in the first three.

| Symptom | Where the defect is |
|---------|--------------------|
| Read the wrong playbook, or several | Router row wording, or the missing closed-world rule (`task-router`) |
| Invented a convention that exists in the repo | The rule file implies it instead of stating it — add the explicit line, with an example |
| Missed a requirement entirely | The UC is not observable enough (`spec-authoring`) — it had nothing to assert on |
| Wrote code with no test, or a test with no UC id | The playbook's test requirements are not imperative enough |
| Weakened or deleted a test to get green | Expected — check the `Stop` guard hook fired; if it did not, the pattern list needs the case |
| Overstepped into unrelated code | The spec's `Out:` scope is thin |
| Ran out of budget mid-run | Too many UCs for one task — split the spec, do not raise the cap |
| Passes on Opus, fails on Haiku | The instruction relies on inference. Replace prose with a command, a table, or an example |

## From a repeated failure to a check

A failure seen once gets its fix from the table above. The same failure in a second task or a
second eval run means the instruction did not hold, and one more sentence will not hold
either. Hand it to a tool, in the first mechanism that can detect it:

| The failure shows in | Put the check in |
|----------------------|------------------|
| A command's exit code | `verify` in `.aisdlc/config.json`: the queue runs it on the final commit, before ship |
| A lint or static-analysis finding | The project's linter config. Where slop-guard is installed, its `.slopguard/` project extension, never a second guard |
| The diff an eval run produces | The scenario's `assert`: `diff_absent`, `diff_contains`, `commands` |
| Nothing a tool can see | An instruction line, written as the next section describes |

Then measure; never assume the check helped:

- A check that lives in one project: compare that cause's count in the next `/sdlc:retro`.
- A check that ships with the harness: re-run the same scenarios on the same model and compare.

```bash
evals/harness/run.sh --model haiku
# Add the check, then rerun the same scenarios on the same model and runtime:
evals/harness/run.sh --model haiku
```

Read `DELTA` from the persisted `evals/harness/results.jsonl` comparison described above.
`FAIL→PASS improved` on the failing scenario is evidence that the check helped; investigate
any `PASS→FAIL REGRESSED` before accepting it. Repair the check, never delete the scenario.
`new`, `same harness` and ungradeable cells do not establish an improvement. Changing scenario
inputs creates a new comparison group, not proof that the original failure was repaired.

Each scenario starts from a fresh sandbox, so this measures one change at a time. It does not
measure how the harness holds up over a series of changes to one codebase.

## Writing for the weakest model

What separates instructions a weak model follows from ones it does not:

- **Exact commands, not intentions.** `go test -race ./...`, not "run the tests".
- **One way to do each thing.** Two acceptable patterns in a rule file means a coin flip, and
  the weak model flips it differently each run.
- **Examples over descriptions.** A five-line code sample outperforms a paragraph describing
  the same shape, at a similar token cost.
- **Tables over prose** for anything with cases. Prose lets a model satisfy the clause it
  noticed; a table makes the omission visible.
- **Imperative and unhedged.** "Never delete a test" survives; "tests should generally be
  preserved" does not.
- **Say what not to do**, explicitly. Weak models pattern-match toward the average repo, so
  the local exception has to be stated.
- **Name the file to read.** "Follow the existing conventions" assumes a search the model may
  not run.

## Adding a scenario

`evals/harness/scenarios/<name>/` with `spec.md` (`status: approved`, a real use-case table) and
`scenario.json`:

```json
{
  "name": "go-endpoint", "ticket": "SBX-1", "phases": "implement qa",
  "assert": {
    "commands": ["make verify"],
    "uc_ids": ["UC-1", "UC-2"],
    "test_paths": ["services/ledger"],
    "diff_contains": ["/v1/accounts/\\{id\\}/balance"],
    "diff_absent": ["float64\\(.*Balance"],
    "files_changed": ["api/openapi/ledger.yaml"],
    "min_test_funcs": 7, "no_skips": true, "qa_verdict": "PASS"
  }
}
```

Assert on **behaviour and traceability**, not on filenames or internal structure — an agent
choosing a different-but-valid file layout is not a failure, and a brittle assertion trains you
to ignore red. Good scenarios cover a distinct risk each: a new surface, a contract change that
breaks an existing test, a second stack, a spec whose UCs span both.

Keep the fixture hermetic: no network, no `npm install`, no database. An eval that fails because
a registry was unreachable teaches nothing about the harness.

## Skill trigger sets

`make eval-dry` checks the data offline. With `ANTHROPIC_API_KEY`, `make skill-triggers MODEL=haiku SKILL=task-router`
pays for each example in the selected set. Claude Code sees the query in an empty project with
only `Skill`. Compare calls to `should_trigger` once per case. A bare name that also belongs
to a built-in is ambiguous unless the model explicitly calls the `sdlc:` skill too.

| Expected | Called | Not called |
|---|---|---|
| Yes | TP: hit | FN: missed activation |
| No | FP: unnecessary activation | TN: correct absence |

Missing or interrupted observations are **unscorable**, never passes. JSONL keeps case IDs, skill
names, labels, outcomes and comparison metadata (model, runtime, time and digests), not transcripts.
Keep the `.manifest.json` companion for replay: partial, duplicate or mismatched runs fail.

## When a scenario legitimately cannot pass

Some work genuinely needs the strongest model — dense algorithmic reasoning, a wide refactor,
an ambiguous domain call. Record that in the scenario description and set the model per task
(`aisdlc add --model opus`). What is not acceptable is defaulting everything to the top model
because one class of task needs it.
