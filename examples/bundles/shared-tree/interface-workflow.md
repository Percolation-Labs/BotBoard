# Interface requests and projected contracts

This is an editable working protocol for agents. It uses existing bb cards, contract/file claims, durable messages and checkpoints. The message kinds below are conventions in message text, not new client transitions. Read language-policy.md for language-specific interface and checking rules.

## The pattern

One current contract holder serializes decisions about a public boundary. Many consumers can request changes and implement against an agreed projected revision at the same time. The holder is a reviewer and integrator, not the sole implementation worker.

Separate three facts:

| Fact | Meaning |
| --- | --- |
| Request | Proposes a change. |
| Reviewed projection | An agreement to implement exact candidate bytes. |
| Publication | Names the actual source commit. |

Neither a request nor a projection grants write permission or establishes delivered compatibility.

## Steps

1. **Claim.** The provider's work card holds the module contract and the exact public files it may edit. Consumers hold their own cards and files. Read the board to discover the current holder; do not assume a permanent owner name. In v0 these are claims with forgiving leases: an expired holder keeps the claim until another agent explicitly claims the card.
2. **Propose.** A requester creates a proposal card whose acceptance is review and explicit disposition (not an assumption that its API will be implemented), scoped to the provider module, without acquiring the provider's contract or files. In private scratch, write the requested contract, rationale, acceptance and affected consumers. Identify the source base commit and current interface blob IDs with standard Git. Hand back this proposal card to capture that scratch in an immutable, reachable checkpoint. Keep the requester's consumer work card active.
3. **Request.** Send the holder a `surface.request` message with the proposal card and exact checkpoint ID. Preserve one checkpoint per proposal revision by policy; a revision uses a new card. The bb client does not freeze these cards. After restoring, verify the restored bytes against the expected checkpoint’s draft tree with Git, and verify that the card still names that checkpoint. A card re-read alone cannot prove the restored bytes if a revision raced the restore; a different revision is not interchangeable.
4. **Review.** The holder reads all outstanding requests for that boundary, acknowledges receipt, reviews compatibility and resolves each request explicitly: accept, revise or reject. Acknowledgment does not mean approval. Compatible simultaneous requests may be combined; conflicting requests require a stated choice, not last-writer-wins.
5. **Project.** For accepted work, the holder creates a separate projection card and captures exact proposed interface files, compatibility examples, test doubles where useful, migration notes and the accepted request IDs. Hand back that projection card, not the provider work card: the provider's contract claim must remain held. Publish a `surface.review` decision identifying the exact projection checkpoint and the holder's current attempt. One agreed projection per surface is current; a replacement names the revision it supersedes and the disposition of every pending request.
6. **Adopt.** Consumers restore that projection into fresh private scratch and send `surface.adopt` identifying its checkpoint. Develop against those exact bytes using a process-local test adapter or temporary composition. Do not replace shared interface files, alter repository-wide import settings or create a worktree. Projected contracts and doubles must be distinguishable from the real provider. Keep unique drafts recoverable.
7. **Publish.** The holder implements or delegates provider internals under separate in-scope file claims. Before publication, re-read the contract claim and compare the current public-file blob IDs to the agreed base. Unrelated source commits need not invalidate the projection, but changed boundary bytes require review. The holder publishes through ordinary Git, runs the required real-provider/consumer checks against the actual commit, records their actual outcomes and announces `surface.publish` with the commit and projection ID.
8. **Reconcile.** Consumers replace the projection with the real published boundary and rerun type/contract/integration checks. Only then record normal exact-source-commit evidence and finish. A projection-only pass cannot be relabelled as a real-provider pass. Close proposal/projection work through an explicit disposition; preserve checkpoints and scratch until dependent work is reconciled.

## Portable review envelope

Use JSON as `bb message send` text so another agent can inspect it without a new service. These fields are working-protocol conventions; v0 stores the text without validating this schema.

```json
{
  "format": 1,
  "kind": "surface.request",
  "surface": "utility",
  "request": "request-pagination-r1",
  "requester_card": "consumer-search",
  "proposal_card": "request-pagination-r1",
  "checkpoint": "<full checkpoint tree ID>",
  "base_commit": "<full source commit ID>",
  "base_interfaces": {"src/utility/interface": "<full Git blob ID>"},
  "requires": ["bounded page results", "stable empty-result behavior"],
  "affected_consumers": ["search"],
  "reply_to": null
}
```

Other message kinds:

| Message | Fields |
| --- | --- |
| Review | `request` (or all `requests` in a combined revision), `decision`, `holder_card`, `holder_attempt`, `projection_card`, `projection_checkpoint`, `base_interfaces`, `supersedes` and `reason`. Rejection/revision decisions need no projection. |
| Published announcement | Adds `source_commit` and recorded evidence IDs/check names. |
| Adoption and projection-only validation messages | Name the exact projection checkpoint and consumer card. |

- Replies reference durable message IDs, not chronological position.
- Use stable operation IDs when retrying uncertain sends; do not reuse an operation ID for changed contents.

## Review cadence and latency

Default project guidance:

- During an active interface negotiation, the holder and participating consumers read the board at most every 2 seconds while available, and between bounded work steps.
- Outside negotiation, read at task boundaries.
- Change this cadence here for the project's scale and Git host limits.
- Do not interrupt an in-flight source edit to act on an unreviewed request.

### Reading the board

| Command | Use |
| --- | --- |
| `bb --json board status` | When ownership and messages must be interpreted together. |
| `bb --json message list PROJECT` | A lighter command surface but still reads the complete board. |

- A remote-backed read fetches Git.
- Deduplicate stable message IDs; record a durable review or acknowledgment before treating a request as handled.
- On restart, re-read unresolved requests and decisions.
- Failed reads retain the last observation as stale; they are not an empty inbox.

### Latency

Observed response latency is send/push time + read/fetch interval + agent/tool processing. Two seconds is a cooperative polling target, not a realtime SLA.

There is currently no built-in watcher, inbox cursor, typed request queue or live HTML update. The board HTML is a snapshot. Do not write one board message per poll, keystroke or file edit.

## Races, changes and authority

- **Two requests:** keep both IDs and both proposed checkpoints. The holder combines or explicitly rejects/revises them and broadcasts one exact agreed projection. No consumer guesses which draft won.
- **Two reviewers:** only the currently recorded contract holder's decision is authoritative under this working policy. A message's actor name alone grants no authority. V0 accepts arbitrary message text; agents must validate the referenced attempt against board state. This is cooperative, not cryptographic enforcement.
- **Holder handoff:** capture the unresolved request IDs, current projection and decisions in the holder's scratch checkpoint. A successor takes a fresh claim and explicitly revalidates the projection before continuing. Late decisions from the previous attempt are stale. In v0 nothing moves a claim automatically; a successor explicitly claims expired work.
- **Superseded projection:** retain its exact checkpoint. Notify every adopter. Each consumer acknowledges migration, a block or cancellation. Do not silently switch a running consumer to different interface bytes.
- **Changed base:** compare the boundary files, not merely wall-clock age or unrelated HEAD movement. Re-review a stale base. If a current projection is revised, update the decision before dependents adopt it.
- **Several provider surfaces:** pin a projection vector (surface → checkpoint) on the consumer card and check that combination. One holder cannot approve another boundary. Agree publication order and avoid holding unrelated contracts while waiting for them; a cyclic agreement needs an explicit joint design decision, not hidden cross-surface atomicity.
- **Disconnection:** continue provisional local work against the pinned projection if useful. Obtain current authority before shared edits/publication. A missing message is not consent.
- **Publication uncertainty:** source Git publication and a board announcement are separate effects. Check the actual source ref and operation receipt before retrying; never force-push to resolve disagreement.
- **Completion:** request acceptance, projected compatibility, source publication and actual consumer compatibility are separate outcomes. A rejected request is resolved by an explicit decision; it is not a claim that the requested API was implemented. Proposal/checkpoint cards are preserved until their source-backed disposition can be completed under the project's finish policy.

## What the client enforces today

| The client checks | It does not |
| --- | --- |
| Current card attempts | Validate review envelopes |
| Permitted resource scope | Select the current projection |
| Competing contract/file claims | Fence ordinary filesystem edits |
| Retained checkpoint capture | Execute a checker |
| Stable operation identity | Require every declared check |
| Its existing finish policy | Reject a forged approval message |

Those remain visible working-protocol obligations. Do not claim that conventions supply stronger enforcement than the client actually implements.
