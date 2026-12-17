# Working in BotBoard

BotBoard is a Git-backed protocol and a small OCaml client named `bb`. V0 implements basic coordination and local packaging; read `protocol/v0.md` for the exact implemented boundary. V1 and hosted release automation remain incomplete. Implement only the slice requested by the user. A roadmap or placeholder is not authorization to implement everything.

## Read before editing

1. [Development manifesto](.botboard/working-protocol/MANIFESTO.md) and the ordered skills in [our bundle](.botboard/working-protocol/manifest.json).
2. [V1 destination](protocol/v1-destination.md), [operation catalog](protocol/operation-catalog.md), [closure register](protocol/contract-closure.md) and [P8 lessons](docs/p8-lessons.md). Then [protocol overview](protocol/README.md), then the specifications for the affected transition. Read [wire layout](protocol/wire-layout.md) and [records](protocol/records.md) before adding stored state.
3. [Agent implementation guide](docs/agent-guide.md): boundaries, dependency direction, scope and evidence.
4. For packaging, [release contract](docs/releases.md) and [CI interfaces](ci/README.md).

These instructions select our working protocol locally. The richer development bundle is not registered: its v1 capabilities are intentionally unsupported by v0. V0 project policy and manual claims do work; do not confuse those with v1 expiry or workspace publication.

## Rules for this repository

- Work in the existing shared working tree. Do not create a Git worktree, per-agent clone or branch workspace for ordinary development, review, packaging or handoff. Never create one merely to avoid coordinating edits. A user explicitly requesting an isolated experiment is the exception; `try` must remain outside the default flow. Disposable clones in tests may model different machines; they are test fixtures, not agent workspaces.
- Keep unfinished edits in small private scratch files when useful. Preserve other workers' edits and unique local work. Do not reset, stash, clean or overwrite shared work to obtain a clean build.
- Divide responsibility through interfaces. Define narrow `.mli` contracts, behavior and typed failures before dividing provider/consumer work. An import gives no permission to edit its provider. Coordinate interface changes with affected consumers.
- Keep files and functions small. At 300 source lines or 40 function lines, split at a meaningful responsibility boundary or record a concrete exception for review. Do not introduce large dispatchers, utility dumping grounds, speculative flags or wrapper layers. These are review rules, not implemented automated gates.
- Use Git for objects, hashing, trees, commits, refs and transport. Do not build replacements, a coordinator server, database or required message broker.
- Keep pure protocol decisions separate from Git, clock reads, processes and filesystems. Pass observations explicitly. Use typed records, variants and errors; validate at the boundary.
- Keep universal invariants in `protocol/`, this project's policy in `.botboard/working-protocol/`, and reusable example policy in `examples/bundles/`. Do not hard-code our prompts in the client.
- Implement one observable outcome, update its contract and test its real failure boundary. No empty modules, placeholder green tests or unimplemented commands presented as working.

## Contractive implementation

Every implementation card names a V0/V1 requirement and a settled interface. The user-authorized v0 scope and its closed narrower contracts are in `protocol/v0.md`. Close the relevant C1–C7 contract detail before dependent runtime code. Missing precision is a defect to repair in that contract, not permission to add a subsystem. Record ordinary decisions and proceed within scope; do not turn contract review into repeated permission requests. New v2 ideas must not become prerequisites of v1.

## Verification and handoff

Build with `dune build`; check the shell with `dune exec bb -- --help` and `dune exec bb -- --version`. `dune runtest` runs the v0 CLI, typed-client and finite stabilization suites with Python 3. For protocol/client/Git/workspace changes, use the invariants and coverage boundaries in [the stabilization plan](test/stability-plan.md); preserve its matrix and batch/failure-stage coverage. Each new failure should name the violated invariant and extend the smallest relevant partition. It is evidence only for those implemented cases, not full v1 conformance. See [planned cases](test/README.md).

Report changed surfaces, checks actually run, remaining uncertainty and recoverable local state. Run relevant checks once, broaden for a real dependency or failure, and keep moving on routine decisions within scope. Publishing and license decisions are described in the release contract; do not activate placeholder workflows as if implemented.
