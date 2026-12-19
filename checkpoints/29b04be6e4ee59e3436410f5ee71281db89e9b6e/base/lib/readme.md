# Implementing BotBoard through interfaces

The system is Git plus the board protocol plus a client. An agent runtime is a caller, not part of the core.

The default workspace is shared; coordination comes from named responsibilities and explicit contracts, not separate worktrees.

## The agreement to understand

### Terms

| Term | Meaning |
| --- | --- |
| Agent | Has identity. |
| Attempt | A particular execution of work. |
| Card | Describes an outcome and permitted surface. |
| Claim | Gives an accepted attempt authority over held resources. |
| Impact | Describes consumers and behaviors a change may affect, which can exceed the files edited. |

### The board

The board is an accepted Git history, normally `refs/heads/botboard` on `origin`. Each transition writes `event.json`, resulting state and a stable operation receipt. Commit-message prose is not the wire format.

Ordinary guarded Git publication resolves competing candidates; a lost response requires receipt reconciliation. A name or progress signal grants no authority.

### Bundles

A project selects an immutable working-protocol bundle tree. Attempts pin it.

- Registration stores data; it does not execute skills.
- Required capabilities must be understood or refused.
- V0 defines its implemented encodings in protocol/v0.md. V1 wire details and lease-clock assumptions remain in the contract-closure register.

### Workspace effects

Workspace edits and board commits are different effects. A successful board push cannot prove local files were changed atomically.

- Preparation, application and reconciliation need explicit contracts.
- Evidence identifies exact content.
- Handoff preserves bases, drafts, policy and evidence; cleanup must preserve unique work.

## Dependency and responsibility map

| Boundary | Owns | Must not own |
| --- | --- | --- |
| `lib/protocol/` | Typed records, invariants, transition decisions and typed errors | IO, current clock, CLI text, project prompts |
| `lib/git/` | Standard Git argv, object/ref access, guarded publication outcomes | Reimplemented Git internals or policy decisions |
| `lib/workspace/` | Scratch capture, safe publication/restore, effect reconciliation | Authority decisions, implicit worktrees |
| `lib/client/` | Orchestration of observed state, decisions and effects | A duplicate protocol or hidden retries |
| `bin/` | Arguments, output, exit status | Business rules |
| `ci/` | Build/package/install/acceptance contracts | Board state or runtime implementation |

### Dependency direction

- Dependencies point from CLI to client, and from client to protocol and effect adapters.
- The pure protocol imports no effect adapter.
- Git and workspace adapters do not import the CLI or client.
- Add shared types only when actual consumers need an agreed contract.
- Existing `lib/botboard.ml` holds shell metadata, not a place to accumulate future behavior.

## Before dividing a change

- Write the observable outcome and permitted modules.
- Name held files and public contracts separately; list known affected consumers.
- Agree inputs, outputs, invariants, failure classes, effects and recovery semantics in the `.mli` and nearby documentation.
- Keep representations private.

### Example: bundle registration

A bundle-registration slice can separate a pure validator from a Git adapter and client orchestration.

| Part | Responsibility |
| --- | --- |
| Validator | Returns validated data or a typed error. |
| Adapter | Reports accepted, rejected or unknown publication. |
| Client | Reconciles receipts; it must not reinterpret a rejected update as success. |

Consumers can use a small contract-compatible fake while the provider is built, but real Git acceptance must also be exercised.

### No stubs

No prescribed module names or empty source stubs are needed before implementation. Introduce the smallest useful interfaces with their first real behavior. A semantic interface change requires coordination even when agents edit different files.

## Daily working loop

1. Read repository instructions and affected contracts; inspect shared changes before editing.
2. Describe the outcome, permitted/held/impact surfaces and evidence owed. Use v0 card and resource claims; the richer development bundle remains repository guidance rather than a registered v0 project.
3. Make one coherent change. Use private scratch as needed; publish finished edits deliberately. Do not create worktrees or duplicate agent checkouts.
4. Verify the affected contract and negative case. For distributed behavior, use disposable test repos and two clones; clean only directories the test created.
5. Update affected interfaces and module-local usage guidance. Record the behavioral specification, decision and observed acceptance in commits and the PR; do not add a review report. Preserve unfinished work for the next agent.

### Caps

Apply the caps and measurement rules in [.botboard/working-protocol/language-policy.md](../.botboard/working-protocol/language-policy.md). Split by independently owned responsibility, not arbitrary fragments; record scoped exceptions before delivery. File/function lengths currently require explicit measurement rather than an automated OCaml gate.

## Contractive work

Use the [v1 destination](../protocol/v1-destination.md) as the scope boundary and [closure register](../protocol/contract-closure.md) as the finite list of missing precision.

- Each card names a V1 outcome, owned interfaces and its evidence.
- Close dependent contract items before runtime code.
- Preserve [P8 lessons](../protocol/p8-compatibility.md), especially complete surfaces, explicit lifecycle endings and observed negative cases.
- New insights may repair contracts; new subsystems need a separate scope change.

## Implementation scope

V0 implements registration, manual claims, evidence and explicit checkpoint handoff. Use the [v0 contract](../protocol/v0.md) and executable tests for current behavior.

The [implementation order](../protocol/implementation-plan.md) describes remaining v1 work, not instructions to recreate v0. Close each dependent contract before adding v1 behavior. The [release contract](../ci/release-contract.md) separates local installation from hosted promotion.

## Readable implementation

### Formatting and size

- Use the checked-in `.ocamlformat` configuration (0.30.0). Format OCaml source rather than compressing expressions to satisfy line counts.
- Keep source files within the 300-line cap and functions within the 40-line cap.
- The command-help declaration and test case matrices are data tables, not dispatch functions.
- Static HTML styling and navigation are editable CSS/JavaScript sources embedded by Dune; they add no runtime files or network dependencies.

### Typed requests

Program against `Request`, `Response` and `Action` records rather than reconstructing positional command lists in library code. `Client.run` is retained only as the CLI/compatibility boundary. Keep a historical accepted receipt's JSON payload unchanged on replay.

### Surfaces

Read [surface-policy.md](../defaults/bundle/surface-policy.md) before reducing a surface to module imports. It preserves culture versus topology, shared resources, typed flows, aspect conventions and private implementation detail. Prefer established tooling selected through language policy; describe missing coverage explicitly.
