---
ticket: PR-97
title: Patch the bundled ESLint dependency advisories
status: approved
stacks: [slop-guard catalogue]
---

# PR-97 — Patch the bundled ESLint dependency advisories

## Problem

Slop Guard installs an ESLint bundle whose locked dependencies are affected by published `cross-spawn` and `minimatch` advisories. Operators need a patched bundle that still installs on the existing supported Node versions and uses the same lint rules.

## Scope

In:
- `plugins/slop-guard/tools/node/package.json` and `plugins/slop-guard/tools/node/package-lock.json` — the patched analyzer bundle, with ESLint and `@eslint/js` held at 9.39.5 and no change to the Node range.
- `plugins/slop-guard/tools/tools.lock-rationale.md` and `plugins/slop-guard/CHANGELOG.md` — current compatibility and the user-visible security update.
- `specs/PR-97/qa/verify_bundle.py` — reproducible verification of the bundle change.

Out:
- ESLint 10, TypeScript 7, the analyzer refresh in #91, and unrelated dependency updates.
- Overrides, lifecycle scripts during installation, baseline rule changes, and CI changes.

Change budget: 120 added lines, 6 files, 2 modules

## Context

- [PR #97](https://github.com/emgiezet/aisdlc/pull/97) — advisory references and the cutoff for introduced npm versions.
- `plugins/slop-guard/tools/tools.lock-rationale.md` — seven-day publication hold and supported Node `^22.18.0 || >=24`.
- `plugins/slop-guard/configs/baseline/eslint.config.mjs` — shipped ESLint configuration.
- `.github/workflows/validate.yml` — required real-binary integration check; no tool skips allowed.

## Acceptance criteria

| id | actor | action | expected observable result | test |
|---|---|---|---|---|
| UC-1 | maintainer | Audit the shipped npm lock against the registry | npm reports zero known vulnerabilities, including none of the advisories listed in PR #97. | integration |
| UC-2 | operator | Strictly install the shipped bundle on supported Node with lifecycle scripts disabled | npm accepts the lock and the installed ESLint executable reports the advertised 9.39.5 and loads the shipped TypeScript baseline. | integration |
| UC-3 | maintainer | Compare the bundle's introduced packages to the registry publication times | Each newly pinned package version was published before or at `2026-12-02T00:00:00Z`; inherited pins are excluded. | integration |

## Open questions

None.
