# 06 · Recovery

A checkpoint is an immutable, coherent snapshot of one attempt's recoverable work. It carries a manifest, base contents, relevant published-but-uncommitted contents, drafts, deletions/modes and evidence tied to exact content. The applicable working-protocol bundle revision is pinned.

Store recovery contents as entries in the board's reachable Git tree. A hash string in JSON is not an object-graph edge and does not by itself make Git transfer or retain the named bytes.

The initial lifecycle is checkpoint-on-hand-back and restore-on-claim. Capture must be coherent with ongoing edits: the future implementation must briefly exclude conflicting writes or detect a changed capture and retry. Continuous autosave is not part of this initial protocol.

Hand-back publishes the checkpoint and responsibility transition in one board commit. Local scratch is not removed on a failed or unknown remote publication. A successor claims a new attempt, checks current bases and restores private scratch; it MUST NOT overwrite newer shared work silently.

The promise is recovery to the last completed checkpoint, not to the last keystroke. Local-only checkpoints and checkpoints accepted by origin are visibly different. Evidence for an earlier version does not become proof of the restored draft automatically.

Same-machine cleanup removes redundant material and preserves unique draft bytes. Optional execution views are derived state, never the only copy of a recoverable draft.

Acceptance: fresh-clone continuation, conflicting shared bases, interrupted capture, unknown push outcome, and stale-owner publication after takeover.
