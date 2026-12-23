# Working in BotBoard

BotBoard is a Git-backed protocol and a small OCaml client named `bb`. V0 implements basic coordination and local packaging; read `protocol/v0.md` for the exact implemented boundary. V1 and hosted release automation remain incomplete.

**Scope.** Implement only the slice requested by the user. A roadmap or placeholder is not authorization to implement everything.

## Read before editing

1. [Development manifesto](.botboard/working-protocol/MANIFESTO.md) and the ordered skills in [our bundle](.botboard/working-protocol/manifest.json).
2. [V1 destination](protocol/v1-destination.md), [operation catalog](protocol/operation-catalog.md), [closure register](protocol/contract-closure.md) and [P8 lessons](protocol/p8-compatibility.md). Then [protocol overview](protocol/README.md), then the specifications for the affected transition. Read [wire layout](protocol/wire-layout.md) and [records](protocol/records.md) before adding stored state.
3. [Agent implementation guide](lib/readme.md): boundaries, dependency direction, scope and evidence.
4. For packaging, [release contract](ci/release-contract.md) and [CI interfaces](ci/README.md).

### What works in v0

These instructions select our working protocol locally.

- The richer development bundle is not registered: its v1 capabilities are intentionally unsupported by v0.
- V0 project policy and manual claims do work.
- V0 claim leases, renew and claiming expired work also work; do not confuse those with v1 workspace publication.

## Rules for this repository

### Files and working tree

- Use lowercase filenames for new project files, including policies, documentation and generated artifacts. Never introduce all-caps filenames.
- Work in the existing shared working tree. Do not create a Git worktree, per-agent clone or branch workspace for ordinary development, review, packaging or handoff. Never create one merely to avoid coordinating edits.
  - A user explicitly requesting an isolated experiment is the exception; `try` must remain outside the default flow.
  - Disposable clones in tests may model different machines; they are test fixtures, not agent workspaces.
- **Society of Mind on one branch (`SHARED-TREE-1`).** Keep unfinished or half-baked edits in small private scratch files; write to the shared working tree only when files are complete and ready to commit. All work in the shared tree must stay committable: committing staged files held by any active live agent is legal and expected—do not unstage, reset, stash, overwrite, or sidestep a sibling's staged files with `git commit --only`. When an agent leaks incomplete or broken work into the shared tree, let the check/CI gate catch it and record `bb ci break`.

### Interfaces and size caps

- Divide responsibility through interfaces. Define narrow `.mli` contracts, behavior and typed failures before dividing provider/consumer work. An import gives no permission to edit its provider. Coordinate interface changes with affected consumers.
- Keep independently owned responsibilities in separate files behind narrow interfaces. Default caps:

  | Measure | Cap |
  | --- | --- |
  | Physical lines per source file | 300 |
  | Lines per function | 40 |
  | Cyclomatic complexity, where measured | 10 |

  Split before exceeding them; any scoped exception names its owner, rationale and compensating check. Follow .botboard/working-protocol/language-policy.md for measurement and enforcement. These are delivery requirements; bb does not automatically enforce them.

### Architecture

- Use Git for objects, hashing, trees, commits, refs and transport. Do not build replacements, a coordinator server, database or required message broker.
- Keep pure protocol decisions separate from Git, clock reads, processes and filesystems. Pass observations explicitly. Use typed records, variants and errors; validate at the boundary.
- Keep universal invariants in `protocol/`, this project's policy in `.botboard/working-protocol/`, and reusable example policy in `examples/bundles/`. Do not hard-code our prompts in the client.
- Implement one observable outcome, update its contract and test its real failure boundary. No empty modules, placeholder green tests or unimplemented commands presented as working.

## Contractive implementation

Every implementation card names a V0/V1 requirement and a settled interface. The user-authorized v0 scope and its closed narrower contracts are in `protocol/v0.md`.

- Close the relevant C1–C7 contract detail before dependent runtime code.
- Missing precision is a defect to repair in that contract, not permission to add a subsystem.
- Record ordinary decisions and proceed within scope; do not turn contract review into repeated permission requests.
- New v2 ideas must not become prerequisites of v1.

## Verification and handoff

### Build and test

```sh
dune build
dune exec bb -- --help      # check the shell
dune exec bb -- --version
dune runtest                # runs the v0 CLI, typed-client and finite stabilization suites with Python 3
```

For protocol/client/Git/workspace changes, use the invariants and coverage boundaries in [the stabilization plan](test/stability-plan.md); preserve its matrix and batch/failure-stage coverage.

Each new failure should name the violated invariant and extend the smallest relevant partition. It is evidence only for those implemented cases, not full v1 conformance. See [planned cases](test/README.md).

### Handoff report

Report changed surfaces, checks actually run, remaining uncertainty and recoverable local state.

Run relevant checks once, broaden for a real dependency or failure, and keep moving on routine decisions within scope. Publishing and license decisions are described in the release contract; do not activate placeholder workflows as if implemented.

## Specifications and delivery history

Follow [.botboard/working-protocol/delivery-policy.md](.botboard/working-protocol/delivery-policy.md). These are working-policy obligations, not automatic bb enforcement.

- Source commits state observable specifications with Clause/Supersedes references.
- PRs use ADR context, decision, consequences and alternatives plus explicit user acceptance and observed evidence.
- Keep the essential Decision block in the last substantive commit; preserve spec commits without squashing.
- Keep current contracts beside interfaces and module guidance beside code.
- Do not create review-round reports, ADR files or docs that restate Git history.

### Documentation

Documentation states the current contract and operating instructions. Correct obsolete text in place; put dated findings, drift reports and editing history in commits/PRs or board evidence.

Keep each language policy separate, selected through language-policy.md.
