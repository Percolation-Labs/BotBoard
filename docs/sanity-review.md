# V1 sketch sanity review

Review date: 2026-12-17. These are specification reviews and repository consistency checks, not runtime protocol tests. This review predates implementation. The current [v0 contract](../protocol/v0.md) and executable tests supersede its shell-only status; its v1 design findings remain relevant.

## Pass 1 — preserve the experiment's lessons

Inspected P8 philosophy, language, code-quality/testing skills, board/lease test structure and release interfaces. Found under-specified lifecycle endings, shared-resource topology, single ownership of boundary types and central integration evidence. Added the [P8 disposition table](p8-lessons.md), with explicit retained, changed and excluded mechanisms. No P8 runtime dependency was introduced.

## Pass 2 — close the operation inventory

Walked initialization through registration, identity, cards, attempts, file/contract acquisition, scope extension, publication, evidence, handoff, communication and completion. Found renew/takeover/release and message storage were implied without a unified inventory. Added [operation catalog](../protocol/operation-catalog.md), attempt/message/evidence/effect records and lifecycle rules. Waiting retains expiry; hand-back/finish release claims; takeover preserves the last accepted checkpoint without pretending uncheckpointed bytes are recoverable remotely.

## Pass 3 — adversarial distributed-state review

Walked competing publishers, lost responses, expired holders, process restart, shared-index contamination, partial filesystem effects and conflicting restores. Corrected the distinction between board authority and actual filesystem exclusion. Made cooperative-client trust explicit. Added cursor replay/divergence rules and refused to call timestamps a solved fencing mechanism. Remaining exact clock, encoding and effect-state decisions are named C1–C6, rather than hidden implementation choices.

## Pass 4 — bound the first usable outcome

Found that “future slices” could absorb signal refs, build infrastructure and worktree management indefinitely. Added [14 bounded V1 outcomes](../protocol/v1-destination.md), explicit exclusions and seven finite contract-closure deliverables. Mapped each outcome to a positive and negative acceptance observation plus one installed-client journey. Build, protocol acceptance and package acceptance are separate claims. V2 ideas cannot become implicit v1 prerequisites.

## Pass 5 — agent entrypoints and repository consistency

Updated README, AGENTS, the development bundle, implementation guide, protocol overview and interactive guide to point at the same destination. Removed the ambiguity that reading a file requires a claim: coordinated editing does, inspection does not. Clarified that each machine has its own workspace, with shared-tree coordination within it. Kept ordinary Git usable, no default worktree/try dependency, and source-size limits as explicit review rules rather than imaginary automated gates.

Checked local Markdown/HTML links, JSON syntax, bundle entrypoints, V1 acceptance coverage, closure references and whitespace. These checks establish document consistency, not semantic correctness or functioning distributed behavior.

## Remaining honesty boundary

The destination is substantially more complete; the interoperable protocol is not yet fully specified. C1–C7 remain open: wire types/encoding, initialization/surface map, clock/lease rules, filesystem effects, evidence/delivery matching, messaging payload/cursor details and packaging provenance/install behavior. Close them through bounded specification work before dependent runtime implementation. Do not report them as solved because their names now appear in a table.
