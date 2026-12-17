# V1 acceptance matrix

Planned cases, not executed tests. Each implemented case must identify exact source, contract and result; each guard must have an observed failing fault. This matrix covers the destination without prescribing a redundant unit test for every sentence.

| Requirement | Positive observation | Fault that must be rejected or recovered |
| --- | --- | --- |
| V1-01 | Fresh remote initialized and inspected from another clone | Existing foreign board or unsupported major is not overwritten |
| V1-02 | Project map and exact registered bundle retrieved remotely | Escaping bundle path, unsupported capability or unmapped source file |
| V1-03 | Rename retains stable agent identity | Old attempt cannot act using a successor's claim |
| V1-04 | Card passes through valid open/doing/waiting/parked paths | Finish from an unheld state or resume after expiry |
| V1-05 | Two contenders leave one accepted resource holder | Stale renew, conflicting contract acquisition, expired claimant |
| V1-06 | Scope extension adds permission, acquisition adds occupancy | Import or scope extension alone is used as write authority |
| V1-07 | Same operation retry returns accepted outcome | Changed request reuses ID; push reply lost; failed fetch presented as empty board |
| V1-08 | Shared-tree draft/put/commit preserves unrelated edits | Changed base, index contamination, interrupted put, hidden try requirement |
| V1-09 | Delivered content has matching local and required central evidence | Skip reported as pass, different content or unrelated green trunk result |
| V1-10 | New machine restores hand-back into private scratch | Missing reachable bytes, conflicting newer shared file or interrupted capture |
| V1-11 | Reader restart replays without losing durable needs | Cursor advanced before processing; read receipt treated as completed action |
| V1-12 | Ended attempt releases resources and disposable data | Unknown publication triggers cleanup; unique draft discarded |
| V1-13 | Inspection distinguishes accepted, provisional and uncertain state | Unavailable remote disguised as fresh accepted status |
| V1-14 | Each advertised platform installs downloaded accepted package | Wrong checksum, missing target, prefix conflict or failed upgrade destroys prior install |

## Combined journey

Install the candidate in a temporary prefix without an existing `bb`. Create a bare remote and two disposable clones representing different machines, not per-agent worktrees. Register a project and bundle, create work and race claims. In one workspace, preserve an unrelated shared edit while opening a draft and publishing scoped changes. Verify and deliver exact source using Git, record central evidence when required, and finish one card.

On a second card, interrupt an effect and reconcile it, checkpoint and hand back, then restore on the other machine and complete it. Re-run a request after a simulated lost response. Restart a durable-message reader between processing and cursor persistence. Confirm no duplicate authoritative effect, no lost unique work, released resources and no default dependency on try or signals.

This journey supplements focused failure cases; it does not replace them. Cleanup is restricted to fixture-created paths. Preserve logs on failure with their exact source identity. No runtime case is currently implemented or passed.
