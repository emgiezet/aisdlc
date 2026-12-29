---
ticket: GH-92
title: Read GitHub PR checks on every admitted gh version
status: approved
stacks: [instructions, bash]
---

# GH-92 — Read GitHub PR checks on every admitted gh version

## Problem

The GitHub tracker descriptors admit gh ≥ 2.40, but **get-pr-checks** fails on admitted builds such as the stock Ubuntu gh 2.46.0. Commands that collect PR checks cannot obtain their documented check records on those installations. The mismatch affects both this repository's configured descriptor and repositories initialized from the shipped template.

Source: [issue #92](https://github.com/emgiezet/aisdlc/issues/92), `bug` label, no comments. Reproduced 2026-12-29 on the owner's host with `/usr/bin/gh` 2.46.0 (Ubuntu ESM package): `gh pr checks 101 --json name,state,link,workflow` prints `unknown flag: --json` plus usage and exits 1 (same for PRs 102, 96, 86); `gh pr view 101 --json statusCheckRollup` succeeds on the same build and returns `CheckRun` records with `name`, `workflowName`, `status`, `conclusion`, `startedAt`, `detailsUrl`.

## Scope

In:
- Re-express **get-pr-checks** in both GitHub descriptors through `gh pr view {n} --json statusCheckRollup`, retaining the JSON array of `name`, `state`, `link`, `workflow` records and gh ≥ 2.40 prerequisites. Use this single path on every admitted version.
- **Added:** Normalize both rollup union members, retain native state strings, collapse reruns to the newest record, and preserve observable failures for unavailable or absent checks as specified below.
- **Added:** Add the offline suite `plugins/sdlc/tests/github_tracker_test.sh`, registered in the existing runner, exercising the real operation extracted from each descriptor rather than a copy of its logic.

Out:
- **Added:** Other operations (including **auth-check**) and other providers, the TEMPLATE contract, installation/update logic, required-check policy, retries and polling.
- **Added:** The five caller commands review, merge, fix-pr, autopilot and merge-buddy; the sdlc-scribe agent; existing merge-buddy dispatch tests. Their empty-result risk is handled by the operation's failure contract, not caller changes.
- **Added:** The merge-gate helper and its separate zero-check policy; the aisdlc runner; CI, Makefile, versions, manifests, pins and lockfiles.
- **Added:** Version detection, upgrading gh, a second compatibility path, fallback to `gh pr checks`, external normalization helpers, or pagination beyond that already performed by `gh pr view`.

Change budget: 260 added lines, 4 files, 2 modules

## Context

References below are to current main (`2ac7cd9`), not this draft's older branch base. Only the two GitHub operation bodies, a new shell suite and its registration are implementation targets; the remaining references are read-only.

- `plugins/sdlc/templates/trackers/github.md:89–90` and `.claude/trackers/github.md:75–76` — **get-pr-checks**. Prerequisites remain at line 10 and **auth-check** at lines 20–22 in each. Current lengths: 113 and 99 lines. Existing jq usage: **check-claim**, template lines 107–111 and configured copy lines 93–97.
- Contract: `plugins/sdlc/templates/trackers/TEMPLATE.md:7–10,59` — descriptor body convention and **get-pr-checks** fields; `plugins/sdlc/templates/trackers/local.md:96–97` — local **get-pr-checks**. The TEMPLATE does not specify empty-result semantics or require `[]`.
- `plugins/sdlc/tests/run-tests:8–13,17–40` — `TESTS_DIR`, `ok`/`bad` and suite registrations; `plugins/sdlc/tests/structure_test.sh:5–16` — sourced/standalone suite convention. The new suite belongs beside these existing suites, not in the live-host tests.
- `plugins/sdlc/bin/merge-gate:71–81` — `checks_for_head` normalization reference only; `:112–123` — independent `gates` check handling. `Makefile:142–147` — descriptor line budget. `.claude/sdlc.md:24,53–64,78–79,84,93–94` — configured tracker, repository budgets, no API contract directory/ADR location, stacks, verification commands and UC-name convention.

### Recorded decisions and caller audit

- **Added — no-check failure:** Return exit 1, empty stdout and exactly `no checks reported on PR #<n>` plus newline on stderr when the rollup is `[]` or `null`. Do not return `[]` successfully. This deliberately differs from the local provider. It preserves the failure boundary of gh 2.50 rather than letting an empty list become evidence of green CI; the PR-number diagnostic avoids requesting another field solely for the branch name.
- `plugins/sdlc/commands/review.md:45–50,165–169` — Signals and CI classification; `plugins/sdlc/commands/fix-pr.md:46–50,54–70` — review/CI transitions. Their per-failing-check/all-green rules do not explicitly reject an empty successful list. `plugins/sdlc/commands/autopilot.md:18–33` — diagnosis can reach its all-required-green row without a nonempty-list condition. Therefore this spec does not claim `[]` would be safe: the operation must fail observably instead (UC-10), retaining all three commands Out.
- `plugins/sdlc/commands/merge.md:26–41,45–49` — installed helper and gate 2; `plugins/sdlc/commands/merge-buddy.md:17–34` — collection through **check-merge**, not direct **get-pr-checks**, on current main (`merge.md:35` names **get-pr-checks** descriptively; the read is `merge-gate` `checks_for_head`, :71–81, which never invokes the descriptor operation). Both use the independent merge-gate path; its legitimate zero-check handling and fail-closed unreadable/truncated checks are unchanged. Neither starts consuming a new empty list from this change.
- `plugins/sdlc/agents/sdlc-scribe.md:14–22` — descriptor execution and caller-supplied classification, not a separate CI gate. It receives the same exit-1 no-check failure, not successful empty JSON. `plugins/sdlc/tests/merge_buddy_dispatch_test.mjs:14–16,63–74,113–128,220` — local descriptor fixture, local checks file and conditional legacy **get-pr-checks** collection; current fixture uses **check-merge**. It is not a GitHub normalization caller and needs no change. The operation body is one backtick-delimited command on a single line immediately after `### get-pr-checks`, followed by one `Returns:` line — the shape `plugins/sdlc/tests/merge_buddy_dispatch_test.mjs:65–68` already extracts (first backtick span after the heading, section ending at the next `### `). The shell suite extracts the body the same way, substitutes `{n}`, and runs it with `bash -c` (no `-e`, no `pipefail`) with the fake `gh` first on PATH.
- **Added — deduplication:** Separate identities by union type: StatusContext `context`; CheckRun the tuple (`name`, `workflowName`), not a delimiter-joined string. Greatest `startedAt` wins regardless of input order; equal timestamps retain the first input record. `startedAt` is compared as the exported RFC 3339 UTC string; a not-yet-started CheckRun exports Go's zero time `0001-01-01T00:00:00Z` and therefore loses to any started record, as in gh 2.50. Distinct workflows and a same-named StatusContext remain distinct. Output array ordering is not contractual. gh's export omits `event`, so same-name/same-workflow runs from different events also collapse: this is an accepted divergence from native gh checks, not an open question.
- **Added — exit semantics:** A nonempty normalized result exits 0 even for `FAILURE`, `ERROR`, `PENDING`, `QUEUED` or `IN_PROGRESS`. Consumers inspect the state field. Fetch failures and no checks are operation failures, not check-result states.

### Chosen decision and rejected alternative

The owner selected the issue's rollup option: retain gh ≥ 2.40 and one self-contained shell/jq normalization path. Reject raising the minimum to 2.50 or adding a version gate in **auth-check**: the owner's supported distribution installation is gh 2.46.0, so that gate would refuse every tracker operation, not merely repair check collection. No version probe or native-check fallback is authorized.

### Upstream evidence

- [`api/export_pr.go` v2.40.0, `PullRequest.ExportData`, lines 48–75](https://github.com/cli/cli/blob/v2.40.0/api/export_pr.go#L48-L75) and [v2.46.0, same lines/symbol](https://github.com/cli/cli/blob/v2.46.0/api/export_pr.go#L48-L75): CheckRun exports `name`, `workflowName`, `status`, `conclusion`, `startedAt`, `completedAt`, `detailsUrl`; StatusContext exports `context`, `state`, `targetUrl`, `startedAt` from `CreatedAt`; both include `__typename`. No `event` is exported. An absent commit node exports `null`.
- [`aggregateChecks` v2.50.0, lines 36–68](https://github.com/cli/cli/blob/v2.50.0/pkg/cmd/pr/checks/aggregate.go#L36-L68): state/name/link/workflow semantics to retain. [`eliminateDuplicates`, lines 95–119](https://github.com/cli/cli/blob/v2.50.0/pkg/cmd/pr/checks/aggregate.go#L95-L119): newest `startedAt`, StatusContext identity by context, CheckRun identity by name/workflow/event. Only the unavailable event dimension and deterministic tie handling differ here.
- [`checksRun` v2.50.0, lines 174–180](https://github.com/cli/cli/blob/v2.50.0/pkg/cmd/pr/checks/checks.go#L174-L180): JSON exporter returns before state-based exit handling. [`populateStatusChecks`, lines 292–300](https://github.com/cli/cli/blob/v2.50.0/pkg/cmd/pr/checks/checks.go#L292-L300): no checks returns an error, not a successful empty JSON array.
- Pagination is already provided at the minimum: [`viewRun` v2.40.0, lines 87–99,119–120](https://github.com/cli/cli/blob/v2.40.0/pkg/cmd/pr/view/view.go#L87-L120), [`finder.Find`, lines 188–191, and `preloadPrChecks`, lines 446–496](https://github.com/cli/cli/blob/v2.40.0/pkg/cmd/pr/shared/finder.go#L446-L496), and [`StatusCheckRollupGraphQLWithoutCountByState`, lines 170–205](https://github.com/cli/cli/blob/v2.40.0/api/query_builder.go#L170-L205). The first 100 contexts are followed by cursor requests while `hasNextPage` is true; subsequent nodes are appended before export. More than 100 contexts are not silently capped by gh 2.40. The descriptor must normalize all returned records without an extra limit or pagination implementation.

### Change-budget derivation

`git log` on the descriptor paths followed by `git show --numstat` gives three comparisons: `566b97d` (GitHub template +3/−1; harness selftest +32/−0 and stub-gh +67/−0), `86fe584` (GitHub template +13/−8; TEMPLATE +4/−3; local +12/−9, within a broader change), and `7fc9503` (initial GitHub descriptor +92/−0, TEMPLATE +61/−0, local +103/−0). Estimate at most 16 added descriptor-body/return-contract lines across the two copies, 242 lines for fixtures, extraction, fake-gh and seven parameterized UC groups, and 2 runner-registration lines: 260 added lines, 4 files, 2 modules (`plugins/sdlc`, `.claude/trackers`). Specs do not count toward the implementation budget. Seven UCs and two stacks remain within profile limits; no decomposition is needed.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-7 | descriptor consumer | executes **get-pr-checks** for a PR with mixed CheckRun records | Exit 0; stdout is a JSON array with exactly `name`, `state`, `link`, `workflow` string fields per record: name from `name`, link from `detailsUrl` (`""` when absent/null), workflow from `workflowName` (empty string when absent/null); `COMPLETED` uses `conclusion`, other statuses pass through. Cover completed `SUCCESS`, `FAILURE`, `CANCELLED`, `SKIPPED`, `NEUTRAL`, plus `QUEUED` and `IN_PROGRESS`; no bucketing to pass/fail/pending. **Added:** native-state and zero-exit regression cases. | unit |
| UC-8 | descriptor consumer | executes **get-pr-checks** for StatusContext records | Exit 0; each record has name from `context`, state unchanged from `state` (cover `SUCCESS`, `FAILURE`, `PENDING`, `ERROR`), link from `targetUrl` (`""` when absent/null), workflow exactly `""`; no raw union fields or wrapper object escape. **Added:** explicit legacy-status coverage. | unit |
| UC-9 | descriptor consumer | executes **get-pr-checks** for repeated check identities | **Added:** One record per typed identity, with the newest `startedAt` winning even when the older record appears last; its state and link are returned. Cover an older failure/newer success and the reverse, repeated StatusContexts, equal-name CheckRuns in different workflows, a same-name cross-type pair, and equal timestamps retaining the first input record. | unit |
| UC-10 | descriptor consumer | executes **get-pr-checks** for a PR with no checks | **Added:** For both `{"statusCheckRollup":[]}` and `{"statusCheckRollup":null}`, exit 1, stdout empty, stderr exactly `no checks reported on PR #<n>` plus newline with the requested number substituted. No successful `[]` reaches callers. | unit |
| UC-11 | operator using an admitted older gh | executes **get-pr-checks** against a fake gh that rejects `pr checks` | A nonempty fixture yields the normalized array and exit 0. Call log contains exactly one `gh pr view <n> --json statusCheckRollup`; no `gh pr checks`, version probe, second path or extra API request is invoked. **Added:** assert the negative call boundary as well as successful output. | unit |
| UC-12 | descriptor consumer | executes **get-pr-checks** when `gh pr view` fails | **Added:** PR-not-found and unauthenticated fixtures each yield non-zero exit (the test asserts ≠ 0), empty stdout, and stderr byte-identical to what the fake `gh` wrote to its own stderr — the operation appends nothing and never prints the no-check diagnostic or `[]`. Include a fixture where the fake `gh` writes partial JSON to stdout and then exits non-zero: the operation's stdout must still be empty. This must hold when the invoking shell has neither errexit nor pipefail enabled. | unit |
| UC-13 | descriptor consumer | executes the same fixture matrix through each GitHub descriptor | **Added:** Both real operation bodies give identical parsed JSON and exit status on nonempty fixtures, and identical stdout/stderr/exit status on failure fixtures. Run UC-7–UC-12 against each copy; do not substitute a test-only normalization implementation. | unit |

UC-1–UC-6 retired with the minimum-version variant (never approved or implemented)

## Non-functional

- Both descriptors remain ≤120 lines without compressing unrelated sections or relaxing Makefile limits. Preserve all unrelated differences between the template and configured copy; keep Prerequisites and **auth-check** unchanged. The operation body is one backtick-delimited command on a single line immediately after `### get-pr-checks`, followed by one `Returns:` line — the shape `plugins/sdlc/tests/merge_buddy_dispatch_test.mjs:65–68` already extracts (first backtick span after the heading, section ending at the next `### `). The shell suite extracts the body the same way, substitutes `{n}`, and runs it with `bash -c` (no `-e`, no `pipefail`) with the fake `gh` first on PATH.
- The operation remains a self-contained executable shell/jq body with its return/failure contract beside it. jq is already used by the GitHub descriptor; add no runtime dependency or standalone helper. Preserve check strings, including unknown future states, rather than inventing a required-check or success policy. `Returns:` line reads: `JSON array of {name, state, link, workflow}; state is SUCCESS|FAILURE|PENDING|…; no checks → one stderr line and exit 1; fetch failure → gh's stderr and non-zero exit.`
- Tests are offline unit tests: extract and execute each descriptor's actual operation body using the shape and invocation above. Use real jq; no network, host gh dependency, login, credentials, account changes, GitHub mutations or model calls. Register the suite in the explicit runner; isolate PATH, fixtures and counters so sourcing it does not damage neighboring suites.
- Every UC has an observable assertion in tests named `GH-92 UC-<n>`; cover both union variants and each new failure/deduplication branch. Compare JSON structurally, not incidental whitespace or array order. UC-13 compares the two providers' copies but does not replace independent expected-output assertions.
- Implementer verification: `plugins/sdlc/tests/run-tests`; `bash -n <changed-shell-files>` and `shellcheck -S warning <changed-shell-files>` (profile fallback: `docker run --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable -S warning <changed-shell-files>`); `CI= make validate`. This draft authoring task runs none of those gates.

## Open questions

None. The owner's compatibility choice, observable no-check failure, event-less deduplication divergence and existing gh pagination are resolved above. Human review and `status: approved` remain required before implementation.
