# What v1 retains from P8

This table records, for each P8 lesson, whether BotBoard v1 retains, changes or excludes it, and which contract carries it.

## Source and reading notes

Reference inspected: p8-build commit `63acfc45d939c488aee25dc7f8cb940f343a6ca6`.

- The paths below identify the historical sources.
- This table carries their relevant meaning so BotBoard needs no P8 checkout to implement v1.
- “Retain” describes intent, not existing BotBoard enforcement.

## Dispositions

| P8 source / lesson | BotBoard disposition | Contract |
| --- | --- | --- |
| ADR-2/3, skills/adr-pull-request.md and PHIL-16: spec commits, ADR-shaped delivery and observed user acceptance | Retain Clause/Supersedes, final-commit Decision block and preserved spec history; explicit PR acceptance sections. No duplicate ADR/review files, custom Git wrapper or inherited auto-merge policy | Shipped delivery-policy.md; PR template |
| Philosophy PHIL-16: done means observed user acceptance | Retain; built, verified, delivered and accepted are distinct | V1 completion, operation catalog |
| Philosophy SRF-3/SRF-10 and PHIL-27: one owner per file and every boundary crossing | Retain exact ownership; include refs, settings, environment, commands and shared types, not only imports | Surfaces; C2 |
| `skills/code-quality.md`, CON-1–4: consumers shape small interfaces | Retain `.mli` contracts and private representations; no duplicated protocol logic | Manifesto, agent guide |
| Philosophy PHIL-48: culture is imposed project-wide and is not drawn | Retain culture/topology distinction, soft contracts and culture faults; include aspects and private-detail classification | Shipped surface-policy.md |
| Philosophy PHIL-28: shared types have one definition, JSON is encoding | Retain single typed owner and derived codecs where appropriate; hand-built JSON is not the domain contract | Records; C1 |
| Philosophy QLT-4: small files enable concurrent work | Retain 300/40 size caps and independent responsibility boundaries; automatic length enforcement remains unimplemented | Project bundle |
| Philosophy PHIL-49: extend Git instead of replacing it | Retain standard objects/refs/transport/merging; no custom Git machinery | Protocol boundaries |
| Philosophy PHIL-18 and LEASE-1/2: small frequent outcomes and explicit endings | Retain acquisition/release, hand-back, takeover and cleanup contracts | Operation catalog; C3/C4 |
| `core/test/board/test_board.ml`: races, failed reads, ref guards, reachability | Retain observable competing-clone and failure cases; no empty-success fallback | Transitions, conformance plan |
| `core/test/lease/test_lease.ml`, progress-based lease activity | Change: authoritative renewals are board transitions; progress grants no authority | Allocation, communication; C3 |
| Philosophy BLD-2–5: local checks plus central combined build | Retain exact local evidence and development-policy central acceptance; ordinary CI supplies evidence | V1-09, C5 |
| Philosophy R22/CHK-32/33: a check must be seen failing | Retain negative-case evidence; no skipped or vacuous green results | V1 completion, conformance plan |
| Philosophy PM-1–4 and VER-4/6: root fixes become contracts/checks | Retain repair of the missing agreement; automate useful checks when feasible | Manifesto and agent guide |
| Philosophy BUS-4/5/8: durable decisions versus cheap progress | Durable messaging in v1; replaceable progress explicitly deferred | Communication; C6 |
| Optional try and shared scratch workflow | Retain shared-tree default; no worktree prerequisite or per-agent workspace factory | Preparation, recovery |
| Release workflow/install/formula: test downloaded bytes before promotion | Retain package acceptance and immutable accepted identity; no P8 wrapper dependencies | Releases; C7 |
| P8 fixed six-test cap, Python packs, automatic merges, build-board refs, bespoke vocabulary restrictions | Not universal BotBoard invariants; no hidden dependencies on them | V1 exclusions |

## What must survive

P8's lesson is not that every mechanism must survive. Its coordination guarantees and failure cases must survive or have an explicit disposition.

A lighter v1 is acceptable; forgetting why P8 needed ownership, evidence, lifecycle cleanup or central integration checks is not.

## Surface-engineering classification

The complete preserved classification, including deliberate differences and representation gaps, is in [surface-policy.md](../defaults/bundle/surface-policy.md). The import-only view is not the definition of surface engineering.
