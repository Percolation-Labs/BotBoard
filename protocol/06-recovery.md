# 06 · Recovery

A checkpoint is an immutable, coherent snapshot of one attempt's recoverable work, stored in the board's reachable Git tree. Recovery returns to the last completed checkpoint, not to the last keystroke.

## Checkpoint contents

A checkpoint carries:

- a manifest;
- base contents;
- relevant published-but-uncommitted contents;
- drafts;
- deletions/modes;
- evidence tied to exact content.

The applicable working-protocol bundle revision is pinned.

## Storage

Store recovery contents as entries in the board's reachable Git tree. A hash string in JSON is not an object-graph edge and does not by itself make Git transfer or retain the named bytes.

## Lifecycle

The initial lifecycle is checkpoint-on-hand-back and restore-on-claim. Continuous autosave is not part of this initial protocol.

Capture must be coherent with ongoing edits. The future implementation must briefly exclude conflicting writes or detect a changed capture and retry.

### Hand-back

Hand-back publishes the checkpoint and responsibility transition in one board commit. Local scratch is not removed on a failed or unknown remote publication.

### Restore by a successor

A successor claims a new attempt, checks current bases and restores private scratch. It MUST NOT overwrite newer shared work silently.

## Recovery guarantees

The promise is recovery to the last completed checkpoint, not to the last keystroke.

- Local-only checkpoints and checkpoints accepted by origin are visibly different.
- Evidence for an earlier version does not become proof of the restored draft automatically.

## Cleanup

Same-machine cleanup removes redundant material and preserves unique draft bytes. Optional execution views are derived state, never the only copy of a recoverable draft.

## Acceptance

- Fresh-clone continuation.
- Conflicting shared bases.
- Interrupted capture.
- Unknown push outcome.
- Stale-owner publication after takeover.
