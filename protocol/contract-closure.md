# Contract closure before implementation

The destination is bounded; the wire and adapter contracts are not yet fully closed. These are specific remaining design deliverables, not permission for runtime agents to invent behavior. Close each item in the normative contract with examples and acceptance cases before implementing dependent operations.

Implementation choices inside a closed interface remain autonomous.

## Register

| ID | Missing precision | Required contract artifact | Blocks |
| --- | --- | --- | --- |
| C1 | Wire versions, ID/path grammar, canonical request identity, all operation payloads and errors | One typed record owner; versioned encoders/decoders; valid/invalid vectors, including retry equivalence and unknown-field policy | All board mutation |
| C2 | Initialization/source binding and complete module/resource map | Guarded absent-ref initialization; exact file ownership including new/deleted files; dependency/shared-resource representation; map-update compatibility with active claims | Project/surface registration and edits |
| C3 | Expiry/clock assumptions and takeover validation | Bounded-skew or explicitly trusted-time policy, exact boundary comparisons, stale renew/takeover cases; documented cooperative-client limitations | Claims, resource authority, shared publication |
| C4 | Filesystem effect records, coherent capture and local exclusion | Prepared/applied/reconciled state table, crash points, index isolation, path/mode/symlink rules, base conflict and cleanup decisions | Open/put, commit coordination and checkpoint restore |
| C5 | Evidence applicability, delivery and finish policy | Source identity, provider/check revision, result algebra, integrated-revision matching and disposition proof; negative changed-content cases | Verification, delivery, finish |
| C6 | Message payload/addressing and cursor persistence | Message/need/ack types, at-least-once replay fixtures, explicit history-start policy, divergent-ref behavior | Messaging and resumable consumers |
| C7 | Package provenance, install atomicity and promotion identity | Exact manifest schema, version generation, archive validation, upgrade recovery and acceptance verdict binding; license/distribution decision | Distribution, never core semantics |

C1–C6 are protocol/interface closure cards, not new products. C7 is delivery closure.

Keep this list finite: a newly found defect attaches to its existing concern or explicitly changes the v1 destination. Do not erase a blocker by silently choosing convenient behavior in a serializer or CLI.

## Closure evidence

Each closure records:

- the decision;
- affected interfaces and consumers;
- example inputs/outcomes;
- rejected alternatives where material;
- the negative case that distinguishes correct behavior.

Preserve these in the relevant contract and Git change history. Do not create a second parallel rule database.

An item moves to closed only when its artifact is present and linked here; planning prose is insufficient. Then implementation can consume the contract.

Closed does not mean implemented, and implemented does not mean accepted. Report those states separately.

## Current state

| Item | State |
| --- | --- |
| C3 | Closed for its v0 slice by [claim liveness](v0.md#claim-liveness-c3); v1 remainder open |
| C2 | Commit-time file ownership closed by [the commit guard](v0.md#commit-guard-c2-slice); the rest open |
| Other v1 C1–C7 items | Open |

### C3: claim liveness

The v0 slice closes:

- project lease policy pinned per attempt;
- client-observed time with an explicit cooperating-client/bounded-skew trust model;
- exact `now >= expires_at` boundary;
- forgiving expiry (the holder keeps authority until challenged);
- renew by the current holder;
- recovery of the same holder's live attempt without implicit renewal ([CARD-DISCOVERY-1](card-discovery.md));
- a claim of expired work by any agent that fences the old attempt and its resources;
- format-0 compatibility;
- negative cases in `test/claim_liveness.py`.

Its v1 remainder is lease interaction with shared-file publication (C4) and the per-record wire layout (C1).

### C2: commit guard

For C2, v0 closes only commit-time file ownership. Under `SHARED-TREE-1`, [the commit guard](v0.md#commit-guard-c2-slice) passes staged paths held by any live attempt in the project (allowing collective commits across live holders) and refuses unheld paths and unmapped new files.

Dependency/shared-resource representation and map-update compatibility with active claims remain open.

### Narrower v0 portions

The [v0 executable contract](v0.md) closes narrower portions for:

- manual claims;
- explicit scratch capture;
- exact-commit reports;
- durable message listing;
- local installation.

### Limits

The protocol sketch defines the destination and constraints; it is not yet a complete interoperable wire specification.

V0 acceptance is implemented in `test/integration.py`; it does not establish the remaining v1 guarantees.
