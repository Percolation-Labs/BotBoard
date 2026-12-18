# 02 · Work allocation

Cards describe outcomes and move through guarded state transitions. Claims protect explicit resources, and only claims published to the authoritative board ref are accepted.

## Cards

A card describes an outcome, acceptance, permitted module surface and state. It is independent of an agent process.

Initial states are `open`, `doing`, `waiting`, `done`, `parked`.

## Card-state transitions

| Transition | Preconditions | Result |
| --- | --- | --- |
| create | ID unused; acceptance and surface valid | Open card. |
| claim | Open card; current policy supported; required authority available | Doing card, holder, new attempt, pinned working-protocol revision. |
| wait | Current attempt holds card; reason recorded | Waiting card with explicit reason. |
| resume | Same accepted attempt; impediment resolved | Doing card. |
| hand_back | Current accepted attempt; coherent checkpoint captured | Open card, checkpoint and responsibility transfer recorded together. |
| park | Open card with no active attempt | Parked card. |
| reopen | Parked card | Open card. |
| finish | Accepted attempt; required evidence and disposition satisfied | Done card. |

Done cards remain done; follow-up work gets another card.

A bundle defines the evidence and delivery conditions needed for finish within core safety constraints.

The [operation catalog](operation-catalog.md) defines renewal, takeover, surface extension and resource release in addition to the card-state transitions above.

Waiting retains authority only while its lease remains valid; it does not suspend expiry.

## Claims

Claims protect explicit resources: a file or module contract. A permitted surface is not a lease on every file in it.

- A claim includes an expiry, holder and attempt.
- Renewal and takeover are guarded board transitions.
- Shared uncommitted contents MUST retain accountable responsibility on hand-back.

## Claims across clones

Across clones, an accepted claim is one published to the configured authoritative board ref. Offline local claims are provisional.

Timeout alone never proves the old worker has stopped; publication must reject stale attempts.

## Acceptance

- Competing claims settle to one accepted holder.
- Waiting and parked work have distinct transitions.
- Takeover preserves recoverable work and rejects the former attempt.
