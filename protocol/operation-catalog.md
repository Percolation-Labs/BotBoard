# V1 operation and lifecycle catalog

These are semantic operation names, not implemented CLI spellings. All mutations use the guarded transition and stable receipt contract in [04](04-transitions.md). Read operations never grant authority. Exact payload types belong to the closure work before runtime implementation.

| Group | Operations | Preconditions and end state |
| --- | --- | --- |
| Board | initialize, inspect | Initialize only an absent configured ref; preserve an existing compatible board, reject incompatible content |
| Project | register, update surface map, select bundle | Source binding and complete map valid; changing policy does not mutate existing attempt pins |
| Agent | register, rename | Stable ID unique; role is descriptive |
| Card | create, extend surface, park, reopen | Acceptance and exact module membership valid; extend records why, never silently expands held resources |
| Attempt | claim, renew, wait, resume, take over | Fresh attempt on claim/takeover; wait retains responsibility; expired attempts cannot resume/renew into new authority |
| Resource | acquire, release | Active accepted attempt; exact file or contract in permitted surface; conflicting acquisition refused |
| Workspace | open draft, prepare put, apply put, reconcile | Explicit bases and held resources; local effects kept distinct from accepted board state |
| Evidence | record verification, record delivery, record central acceptance | Exact source identity and provider; observation is not implicit completion |
| Recovery | capture checkpoint, hand back, restore | Reachable immutable checkpoint; hand-back and responsibility release in one commit; restore into private scratch |
| Completion | finish | Selected policy satisfied for delivered contents; no undisposed unique work or outstanding held resources |
| Messages | send, acknowledge, resolve need | Durable message ID and addressing; delivery receipt does not mean action completed |
| Reads | inspect cards/surfaces/evidence/checkpoints, read messages | Explicit board revision and local/remote freshness; no fabricated empty result on fetch failure |

## Resource and attempt lifecycle

A card attempt and its resource claims are different records. Claiming a card does not silently claim every file. File and contract resources have exact identities; module membership is permission, not occupancy. A file edit that changes a declared public interface requires both file and contract authority.

Wait retains the attempt and its resources; it does not freeze expiry. Renew is an accepted transition. Resume requires current unexpired authority. Release refuses to abandon accountable shared uncommitted bytes without a recorded disposition. Hand-back releases all claims while the checkpoint carries responsibility for preserved bytes. Finish releases all claims atomically with its board transition after disposition is satisfied. Park applies only to unheld open cards.

Takeover records a new attempt and invalidates the old attempt's resource claims. It retains the last accepted checkpoint and does not claim to recover uncheckpointed local bytes. Old scratch is preserved; it may be inspected and explicitly reconciled, never silently published with successor authority. No timer process is needed for collection: acquisition/takeover validates expiry and records the change.

Unknown publication outcomes preserve all unique local data. A reconciled accepted receipt may permit cleanup; failure or uncertainty may not. Disposable drafts, capture staging, local exclusion records and test fixtures each need a named creator, release condition and interrupted-cleanup rule in their implementing interface.

## Delivery and completion

Delivery uses ordinary Git commits and transport. The board records the source repository and exact delivered revision plus evidence. Source-ref publication and board recording are separate, reconcilable effects; no multi-ref atomicity is promised. If source publication succeeded but board recording did not, discover the source fact and finish recording it using the same operation identity.

Verification identifies both the checked source contents and applicable check/policy revision. A changed delivery or restored draft cannot inherit a pass for different contents. Central acceptance binds the integrated source revision and its provenance to delivered work; an unrelated green trunk build is insufficient. Exact ancestry/evidence matching is closure item C5.

A done card is terminal. A new problem becomes follow-up work, with the missing contract and root-fix evidence named. Do not reopen history to pretend the earlier evidence was for new bytes.
