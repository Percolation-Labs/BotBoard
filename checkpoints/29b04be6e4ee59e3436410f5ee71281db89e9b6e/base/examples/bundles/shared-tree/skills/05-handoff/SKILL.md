---
name: checkpoint-handoff
description: Transfer responsibility with enough Git-reachable state for another worker to continue.
---

# Leave work recoverable

Before hand-back, capture a coherent checkpoint of drafts, base versions, relevant published-but-uncommitted files, deletions/modes and content-bound evidence. Include the pinned working-protocol revision.

Publish the checkpoint and responsibility transition together through the board. Keep local bytes until the outcome is known. A failed or unknown push is not permission to delete the draft.

The next worker claims a new attempt, compares current shared bases and restores small scratch copies. It does not blindly overwrite shared files or require the predecessor's machine or worktree.

State the boundary: recovery reaches the latest completed checkpoint. Never imply unsaved edits are already durable. Preserve unique local files during cleanup; execution views are disposable only because the actual work is stored elsewhere.
