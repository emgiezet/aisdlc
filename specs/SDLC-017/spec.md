---
ticket: SDLC-017
title: Refresh the mature analyzer pins to the 2026-12-21 cutoff
status: draft
stacks: [slop-guard catalogue]
---

# SDLC-017 — Refresh the mature analyzer pins to the 2026-12-21 cutoff

## Problem

Ten of the fifteen analyzers Slop Guard installs are pinned behind mature releases of their own major line, so operators lint with analyzers up to two minor versions old. The previous refresh, PR #91, was closed unmerged: upstream overtook every version it proposed, its QA reported PASS on a host where two analyzers could not run, and no check carried a use-case id. Operators need the pins moved to releases that have cleared the seven-day publication hold, with evidence that every pinned analyzer still installs and runs.

## Scope

In:
- `plugins/slop-guard/tools/tools.lock.json` — Betterleaks 1.10.1, golangci-lint 2.16.0, hadolint 2.17.0, jscpd 5.4.4, PHPStan 2.4.0, shellcheck 0.12.0, tflint 0.66.0, zizmor 1.33.1, Ruff 0.17.8 and Checkov 3.4.3, each binary and PHAR entry with its four platform assets.
- `plugins/slop-guard/tools/python/requirements.in` and `plugins/slop-guard/tools/python/requirements.lock` — the same Ruff and Checkov versions, with the transitive pins resolved at the cutoff.
- `plugins/slop-guard/tests/catalog_test.sh` — offline consistency checks between the tool lock, its asset URLs and hashes, and the Python requirements.
- `plugins/slop-guard/CHANGELOG.md` and `plugins/slop-guard/tools/tools.lock-rationale.md` — the refresh, the releases still under hold and the reason Checkov stops at 3.4.3.
- `specs/SDLC-017/qa/` — a reproducible verification script whose checks carry the use-case ids below.

Out:
- Major-line changes: Betterleaks 2, Opengrep (owned by #93), Psalm (owned by #94) and ESLint 10 (owned by #95). The Opengrep and Psalm entries stay exactly as they are, including in-major releases.
- The Node analyzer bundle under `plugins/slop-guard/tools/node/`: patched in #97, no advisory reported.
- Releases published after the cutoff: hadolint 2.18.0, jscpd 5.5.0, PHPStan 2.4.1 and Checkov 3.4.16 or newer.
- Raising the Python 3.9 floor of the Python lock; Checkov 3.4.4 and newer require Python 3.10.
- The tflint AWS ruleset pin and everything else under `plugins/slop-guard/configs/`, `plugins/slop-guard/rules/`, `plugins/slop-guard/skills/` and `plugins/slop-guard/tests/fixtures/`.
- CI workflows under `.github/workflows/`, including the uv and PyYAML versions installed by the Validate job.
- Plugin version fields, and deleting, skipping or weakening any existing test.

Change budget: 240 added lines, 7 files, 2 modules

## Context

- `plugins/slop-guard/tools/tools.lock-rationale.md` — the seven-day publication rule, the local hashing procedure and the version bump procedure.
- `plugins/slop-guard/tools/tools.lock.json` — fifteen entries; twelve carry `assets` for `linux-amd64`, `linux-arm64`, `darwin-amd64` and `darwin-arm64`, while `ruff`, `checkov` and `eslint-stack` point at a language lock.
- `plugins/slop-guard/tools/python/requirements.lock` — a universal hash lock for Python 3.9, 133 packages on the base commit.
- `plugins/slop-guard/lib/tools.sh` — `install_tool` verifies each downloaded asset against the recorded hash before extraction.
- `plugins/slop-guard/tests/tool-integration` — real-binary parser tests; `SLOPGUARD_IT_REQUIRE=1` turns a skipped tool into a failure.
- `plugins/slop-guard/scripts/validate-configs` — `--strict` counts a skipped tool as a failure; `make validate` passes it when `CI` is set.
- `.github/workflows/validate.yml` — the `validate` job installs PHP 8.3 and all fifteen tools, then runs `make validate` and `make tool-integration`; it is the only host in this pipeline where PHPStan and Psalm execute.
- `specs/PR-97/qa/verify_bundle.py` — the nearest sibling: use-case-named checks for a pin change, including a publication-time check against a fixed cutoff.
- Cutoff: `2026-12-21T00:00:00Z`. Publication times read on 2026-12-28: Betterleaks 1.10.1 `2026-11-12`, golangci-lint 2.16.0 `2026-12-09`, hadolint 2.17.0 `2026-12-18`, jscpd 5.4.4 `2026-12-17`, PHPStan 2.4.0 `2026-12-04`, shellcheck 0.12.0 `2026-12-03`, tflint 0.66.0 `2026-11-08`, zizmor 1.33.1 `2026-11-22`, Ruff 0.17.8 `2026-12-17`, Checkov 3.4.3 `2026-11-02`.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|----|-------|--------|----------------------------|------|
| UC-1 | maintainer | runs the slop-guard unit suite against the shipped tool lock | Every entry with `assets` has exactly the four supported platforms, each asset URL contains that entry's `version`, and each `sha256` is 64 lowercase hex characters; the suite fails naming the tool when one asset breaks any of the three. | unit |
| UC-2 | maintainer | runs the slop-guard unit suite against the Python requirements | The Ruff and Checkov versions in the tool lock equal the `==` pins in `requirements.in` and in `requirements.lock`, and every package in `requirements.lock` carries at least one `sha256` hash; the suite fails naming the package on a mismatch. | unit |
| UC-3 | maintainer | compares the tool lock with the base commit | The ten versions listed under `In:` are recorded; the `eslint-stack`, `jq`, `kube-linter`, `opengrep` and `psalm` entries are byte-identical to the base commit. | integration |
| UC-4 | maintainer | downloads every asset URL of the eight changed binary and PHAR entries | The SHA-256 of each of the 32 downloads equals the hash recorded for it. | integration |
| UC-5 | maintainer | reads the publication time of each of the ten changed releases and of every package version in `requirements.lock` | Each is at or before `2026-12-21T00:00:00Z`; for each of the ten changed releases, no newer stable release of the same major line that supports the four platforms and Python 3.9 exists at or before that time. | integration |
| UC-6 | operator | runs `plugins/slop-guard/bin/slopguard doctor --install --all` with empty plugin data and plugin-only tool sourcing, in the `validate` CI job | Exit status zero; all fifteen tools install, and each of the ten changed tools reports the version recorded in the lock. | integration |
| UC-7 | maintainer | runs `SLOPGUARD_IT_REQUIRE=1 make tool-integration` in the `validate` CI job | Zero failed and zero skipped cases; the count of known cases is not higher than on the base commit. | integration |
| UC-8 | maintainer | runs `make validate` with `CI=true` in the `validate` CI job | Exit status zero; `validate-configs` reports zero failed and zero skipped rows. | integration |

UC-1 and UC-2 are added: they are the offline invariants a pin change can break. UC-3 to UC-5 replace the unlabelled command runs of PR #91.

## Non-functional

- Evidence for UC-6 to UC-8 is the `validate` job run on the pull request's head commit. A run on a host where any pinned tool is skipped is not evidence, and a QA report must not record PASS from one.
- Every changed hash is computed from a local download, never copied from a release page or a checksum file.
- Checks for UC-3 to UC-5 use the network and therefore live under `specs/SDLC-017/qa/`, outside the suites that run on every commit; UC-1 and UC-2 must run offline.

## Open questions

None.
