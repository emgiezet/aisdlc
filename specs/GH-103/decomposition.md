# Decomposition — GH-103

Source: https://github.com/emgiezet/aisdlc/issues/103 (Stage 1 of plan #112)

Estimate: about 560 added lines · 16 files · 6 modules (budget 400/15/6). The original single draft combined the issue's scope (help text, README, `docs/ai-sdlc.md`, the `init_state` comment) with runtime attribution of refused tool calls (hook denial records, phase-log lines, `permission_denials` reporting). The issue does not list the runtime part ("README, pomoc CLI i komentarze przy ustawieniach"). It also carries the only open question. An independent review assigned every use case to one side of that seam.

Seam: vertical by use case. The documentation slice ships the operator-facing fix the issue asks for. The attribution slice adds the runtime signal on top of it. The owner can approve or drop it separately.

| Slice | Outcome a user or operator can see | UCs | Budget | Depends on |
|---|---|---|---|---|
| `GH-103-a` | `aisdlc help`, README and `docs/ai-sdlc.md` state the headless permission boundary per runtime. They explain how to inspect a refused call with existing artefacts and never advise widening `allow`. The readiness refusal says whether the call failed or the response was invalid. | UC-1, UC-6a, UC-7, UC-8, UC-9 | 160 lines / 5 files / 5 modules | — |
| `GH-103-b` | The phase log names the layer that refused a tool call: an aisdlc hook (from a per-phase denial record) or Claude Code's permission layer (unattributed `permission_denials`). The failure hint counts them. | UC-2, UC-3, UC-4, UC-5, UC-6b | 400 lines / 13 files / 6 modules | `GH-103-a` |

Order: -a → -b. -a merges on its own; -b documents its log lines in the help text and the Failure modes row that -a writes.
Deferred: on 2026-12-29 the owner set `GH-103-b` aside. It stays `status: draft` and is not queued; `GH-103-a` ships alone.
Not sliced out: UC-6 split into UC-6a (help, comment, readiness reasons) and UC-6b (runner-written refusal lines). Ids UC-1–UC-8 keep their original numbers; UC-9 is new. `GH-103/spec.md` is kept as the superseded record of the original draft.
