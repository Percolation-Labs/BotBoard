# Many consumers. One reviewed interface.

A surface is a negotiated boundary, not just a list of files. The holder serializes decisions about the boundary. It does not serialize every consumer's implementation.

Consumers should be able to ask for a utility function or API change and continue work against an identified future contract while its current holder reviews and integrates those requests.

```mermaid
flowchart LR
  A[Consumer A: request pagination] --> Q[Durable request inbox]
  B[Consumer B: request stable sorting] --> Q
  Q --> H[Current utility contract holder]
  H --> D{Review both requests}
  D -->|compatible| P[Projection r1: exact checkpoint]
  D -->|conflicting| R[Explicit revision or rejection]
  P --> CA[Consumer A works against r1]
  P --> CB[Consumer B works against r1]
  P --> I[Provider implements r1]
  I --> G[Publish actual Git commit]
  CA --> V[Verify consumers against real provider]
  CB --> V
  G --> V
  V --> F[Record source-bound checks and finish]
```

## Objects and authority

| Object | Existing bb mechanism | Meaning |
| --- | --- | --- |
| Provider work | Work card + contract/file claims | Current attempt owns publication responsibility for this boundary |
| Consumer work | Separate work cards + their own file claims | Parallel implementation stays within each consumer's scope |
| Request revision | Proposal card + scratch checkpoint | Exact requested interface and rationale, without stealing the provider's claim |
| Agreed projection | Separate projection card + scratch checkpoint | Reviewed candidate interface bytes, examples and migration agreement |
| Request/review/adoption/publication | Durable messages with structured text | Inspectable decisions addressed to holder and consumers |
| Actual delivery | Ordinary source Git commit + evidence | The real provider exists at an exact revision and has observed checks |

The provider keeps its contract claim while publishing a checkpoint on the separate projection card. Handing back the provider's work card would release its claim and is the wrong operation for this step.

Consumers need no worktree: their projected interfaces and compatible doubles live in private scratch, composed only into their local test process.

## A review is not publication

The working protocol distinguishes these stages. These are message-level decisions, not extra v0 card statuses:

| Stage | Required observation | What consumers can do |
| --- | --- | --- |
| Requested | Request ID, exact proposal checkpoint, base interface blob IDs, acceptance | Explore provisionally; do not assume agreement |
| Acknowledged | Holder names the request message | Know it was received; still no approval |
| Accepted for implementation | Current holder names one exact projection and dispositions for its request set | Pin and adopt that projected interface |
| Superseded / revise / rejected | Explicit reason, replacement or required action | Preserve work, migrate or block; never silently swap bytes |
| Published | Source commit and matching projection identified | Obtain the real provider and run compatibility checks |
| Reconciled | Consumers checked the real published boundary | Record actual commit-bound evidence and complete work |

### Simultaneous and late requests

- For simultaneous compatible requests, the holder creates one combined projection.
- For incompatible signatures, it asks for revision or selects an explicitly justified alternative.
- Both request IDs remain visible.
- A newly arriving request either joins a reviewed next projection or receives a disposition; it does not mutate the contract a consumer already pinned.

### Verifying restored bytes

Each projection revision uses a new card/checkpoint by working policy. V0 restore uses the card's current checkpoint, so a consumer verifies restored bytes against the named checkpoint’s draft tree using Git, as well as re-reading the card’s checkpoint identity.

A later card re-read alone cannot establish which bytes were restored during a race. If they differ, stop adoption and resolve the revision. The core does not enforce immutable proposal cards.

## Polling and review

The shipped workflow recommends reading every two seconds while actively negotiating and between bounded work steps. This is editable project guidance, not a timer built into the client.

- A holder reads `bb --json board status` to see messages and current authority from the same snapshot.
- Requests are durable and deduplicated by message ID; a durable review, rejection or revision resolves them.

### Latency

Remote latency includes Git publication, fetching and agent processing. No realtime SLA or live HTML inbox is currently implemented.

The pattern supports low-latency cooperative review with existing commands; an integrated watcher/cursor is a distinct, still-unimplemented convenience.

### A future UI

A future first-class UI can derive a holder inbox and projection/adopter view from these records. It must not treat arbitrary text as an authenticated approval. Typed request/review records, automatic stale-decision rejection and mandatory check-set enforcement would be protocol changes, not merely UI labels.

## Ready to use today

### The shipped procedure

The full procedure and message envelope are shipped in [interface-workflow.md](../../defaults/bundle/interface-workflow.md).

1. New `bb init` scaffolds copy it into `.botboard/bundle/interface-workflow.md` and register it as a bundle entrypoint.
2. Change the cadence and project-specific review rules there, then run `bb project configure`.

Language-specific rules remain separately editable in `language-policy.md`.

### The executable example

The [executable example](readme.md) drives three scripted actors through concurrent requests, contested contract acquisition, combined projection, two consumer adoptions and source publication. It uses real bb commands, checkpoints and Git commits in one shared tree.

It exercises the coordination mechanism using JSON interface bytes; it does not claim to implement a language-specific provider or prove typed API compatibility.

Observed local run:

- Both requests were retained.
- One simultaneous send hit a compare-and-swap conflict and succeeded after re-reading/revalidating.
- An attempt to take the occupied contract was rejected.
- Checkpointing the projection left the provider claim intact.
- All seven cards finished with zero resources held.
- The repository contains exactly one worktree.

### What is not needed

No coordinator server, broker, replacement Git store, mandatory agent checkout or language-specific client branch is needed for this pattern. Its authority remains cooperative in v0: messages alone cannot grant rights, and the client does not fence arbitrary shared-file writes.
