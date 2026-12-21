# V0 stabilization surface

A finite coverage argument for the implemented protocol, not a proof that arbitrary environments cannot fail.

- **Stopping condition:** completion of the matrix below with zero unexplained invariant violations.
- **Out of scope:** new product features are outside this pass.

## Invariants (the test oracles)

1. Rejected protocol mutations leave the accepted board tip and source unchanged. Failed preparation may leave unreachable Git objects; it must not change accepted state.
2. Accepted mutations create one child of the observed board commit. Same-ID/same-input retries return the original receipt without another transition; changed requests conflict.
3. Only the current holder and attempt can change a held card or acquire its resources. Open/done cards have no holder. Hand-back/finish release resources. Old attempts never regain authority through batching.
4. Completion uses the attempt's pinned policy and evidence for its exact commit. A newer observation supersedes an older result for the same check identity.
5. Claims on the same resource cannot both succeed. Independent accepted operations are retained, even when overlapping publication produces conflicts requiring explicit retries.
6. Board operations preserve source HEAD, staged index bytes, worktree edits, unrelated refs and unique scratch. Setup is a documented multi-step exception; restore writes only a new destination and retains partial output.
7. Read requests validate project scope. Unknown scope must not look like a successful empty result.
8. Captured tree IDs remain exact and reachable; supported path names and modes survive restore. Unsupported input is rejected before its dependent filesystem effect.

## Parameter partitions and planned coverage

| Surface | Equivalence classes / boundaries | Test treatment |
| --- | --- | --- |
| Card authority | open/doing/waiting/done × current actor/wrong actor/stale attempt × claim/wait/resume/acquire/evidence/finish/hand-back | 80 distinct state/request cases from the 84-cell cross product through real CLI; reset only the disposable board fixture between independent cells. Every successful mutation is replayed. |
| Finish policy | commit/verified/central × absent/skipped/failed/unit-passed/central-passed evidence | Full 15-cell cross product; exact-commit mismatch, supersession and pinned-policy changes covered by sequence tests. |
| Request identity | fresh/same-ID-same-input/same-ID-changed-input; 0/1/64/65-byte IDs; blank/Unicode/control-containing text | Boundary table with accepted-tip/source invariants. Every mutating request family replayed, including captured registration/configuration/hand-back inputs. |
| Scoped reads | known empty/known populated/unknown project × messages/instructions | Explicit cases; read-only board/source invariant. |
| Commit guard | held/unheld/other-holder/unmapped × modify/add/delete/rename (both paths) × empty index; explicit/configured/missing agent; unreadable board; real pre-commit hook | `commit_guard.py` through real Git; refusals preserve board tip and index bytes. |
| Bulk file acquisition | explicit duplicates/staged/module; empty selection; mixed valid/conflicting/unmapped paths; changed selection on retry; stale holder; rename endpoints | `commit_guard.py`: one publication, replay without a new commit, full conflict diagnostics and no partial state on refusal (C2-BULK-1). |
| Capacity and scope | cap−1/cap/cap+1; mapped/unmapped file; same/different module; active/inactive map edit | Boundary and sequence cases. |
| Batch interactions | independent messages; duplicate delivery; same-ID conflicting messages; competing claims; hand-back/reclaim/stale writes | Contended groups under local and remote authority. Validate winners/receipts then explicitly retry only rejected independent operations. No production auto-retry. |
| Sequential order | evidence pass→fail→pass; policy change before/after claim; resources→wait→resume→handoff→new claim; terminal state retries | Deterministic sequences with checks after every operation, plus independent-operation order permutations. |
| Effects | root/nested cwd; SHA-1/SHA-256; full/shallow history; normal/whitespace/unsupported paths; empty/executable/symlink draft entries | Existing review suites, with the new matrix also run under SHA-256. |
| Publication failure | rejection before acceptance/lost response/competing tip/unreadable/invalid reconciliation; default-connection change during capture; unrelated Git configuration | Existing fault-injection and transport suites; extend only for uncovered invariant failures. |
| Rendering and installation | escaped/control text, narrow viewport, selectors, keyboard, print; installer ownership/checksum/platform | Existing suites and retained browser evidence. No new UI behavior in this pass. |

## Why these combinations

| Decided jointly by | Treatment |
| --- | --- |
| State, authority and operation (whether a transition is legal) | A full cross product. |
| Policy and evidence (completion) | Another full cross product. |
| Filesystem/transport faults | Exercised at their effect boundaries rather than multiplied across every transition. |

Same-board contention is checked under both authority modes; independent work and duplicate deliveries need different oracles.

### What "batch" means

Batch means caller-issued operations arriving concurrently or sequentially; v0 has no atomic multi-command transaction. C2-BULK-1 is one atomic file-acquisition operation, not a multi-command batch.

- The expected result is a valid accepted prefix with explicit conflicts and recoverable retries, not all-or-nothing batch rollback.
- Wall-clock winner order is deliberately not asserted.
- Claim has no attempt parameter. Its four stale-attempt cells are identical to the current-actor cells and are omitted; stale attempts remain covered for all six holder operations.

## Remaining bounds

### Not claimed

- formal verification
- exhaustive arbitrary-length trace search
- hostile same-user filesystem isolation
- arbitrary raw-ref writers
- network timeout guarantee
- Unicode-normalization portability guarantee
- load/soak benchmark
- full V1 conformance

### Prerequisites

Cooperative Git source history, supported filesystems and stable capture inputs remain prerequisites.

### Remote topology

A command pins the selected remote name and board ref; arbitrary concurrent rewriting of that remote's transport URLs, credentials or external Git configuration is outside this guarantee.

Git push/fetch URLs may differ. The topology test requires receipt confirmation at the read authority; mismatched endpoints must not return false success. Writes already sent to a misconfigured push endpoint cannot be rolled back by this check.

Hosted Linux CI and package installation are separate evidence from local source tests.

## Recording results

Record observed results in the spec commit and PR acceptance; update the affected interface or protocol for contract changes. Do not create a chronological review report.

Test counts describe cases run, not a probability of correctness.
