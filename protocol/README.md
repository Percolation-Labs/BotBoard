# A protocol we can inspect. A system we can test.

Status: v1 design draft. The [v0 contract](v0.md) describes implemented behavior and its narrower wire format. MUST, MUST NOT and SHOULD in the v1 documents define the destination, not complete current-client conformance.

BotBoard is a versioned agreement over Git-backed state. Clients execute its transitions; a Git remote accepts a shared history. Human instructions are supplied by a project-selected working-protocol bundle.

Read the [bounded v1 destination](v1-destination.md), [operation catalog](operation-catalog.md) and [contract closure register](contract-closure.md) before implementing. The destination is fixed enough to divide work; seven explicit contract details still block dependent implementation.

## Concerns

| Concern | Specification | Question |
| --- | --- | --- |
| Identity | [01](01-identity.md) | Who is acting, in which attempt? |
| Work allocation | [02](02-work-allocation.md) | What outcome is owed, and who holds responsibility? |
| Surface engineering | [03](03-surfaces.md) | What may change, what is held, and what can be affected? |
| Durable transitions | [04](04-transitions.md) | What is accepted, persisted and safe to retry? |
| Work preparation | [05](05-work-preparation.md) | Where do unfinished and published bytes live? |
| Recovery | [06](06-recovery.md) | What can another worker reconstruct? |
| Communication | [07](07-communication.md) | What must survive, and what can be replaced? |
| Registered working protocols | [08](08-working-protocols.md) | Which settings and instructions bind this project and attempt? |

## Boundaries

- Git supplies content identity, object storage, history, refs and transport.
- BotBoard supplies typed records, transition preconditions, ownership, evidence and recovery semantics.
- Bundles supply selected policy settings and human/agent procedures. Unsupported mandatory policies cannot be silently accepted.
- Git host credentials authorize repository access. An agent label alone is not an authenticated security principal.
- The filesystem is separate from the board. A Git commit cannot atomically update arbitrary working files and a remote ref.

The initial topology is one configured board ref, `refs/heads/botboard`, on one configured remote, normally `origin`. Multiple projects may share the board. Local-only mode is a distinct mode and MUST NOT claim distributed exclusivity.

See [wire layout](wire-layout.md), [record fields](records.md) and [conformance cases](../test/README.md). Exact JSON schemas and an executable transition implementation are intentionally not supplied as if already settled. They are prerequisites of the first implementation slice.
