---
name: botboard-development-start
description: Read the project's development manifesto and accepted contracts before changing BotBoard.
---

# Start with the agreement

Read [the manifesto](../../MANIFESTO.md) in full, then [the settings](../../settings.json). These are the instructions for developing BotBoard, not universal rules for projects using its protocol.

Read `lib/readme.md` from the repository root for the implementation boundaries and working loop. Do not create a worktree or duplicate checkout for ordinary development.

Read `protocol/v1-destination.md` and `protocol/contract-closure.md` from the repository root. Name the V1 requirement being filled and close its dependent contract detail before runtime code; do not add v2 mechanisms to complete v1.

Read the affected protocol specification and public interfaces. Identify the outcome, acceptance, permitted surface, held resources and affected consumers before editing. Keep implementation within the current task's authorization; a planned module is not permission to build it.

Read `protocol/v0.md` for implemented commands. This richer development bundle remains selected through repository instructions; its v1 capabilities are not supported by the v0 client. Do not claim runtime enforcement, accepted claims or remote checkpoints that do not exist.

When registration becomes available, discover this bundle through the board and pin its immutable revision to the attempt. Do not let a local bundle edit silently change active work's agreement.

Read [the full surface-engineering classification](../../surface-policy.md): culture, topology, shared things, typed flows, aspects and private detail. A module DAG is only one view.
