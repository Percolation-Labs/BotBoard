# 05 · Work preparation

The core protocol describes candidate contents, their bases, their ownership and their publication state. It MUST NOT require a worktree per agent or a try view to participate.

The default example bundle uses one shared working tree per workspace and small private scratch spaces per card. Opening copies only the necessary files. Put deliberately publishes finished edits. Code commits and verification identify exact contents.

These facts are separate: drafted, published to the shared filesystem, committed, verified, delivered and centrally accepted. A board state MUST NOT collapse them into one green flag. Evidence records identify content, provider, check scope and outcome.

Local paths are machine-local implementation details. Shared records use project-relative paths and content IDs, not another machine's absolute scratch path. File modes, symlinks, deletions and allowed path handling need explicit validation before restore or publication.

`try` is an optional execution facility. No default state transition depends on having run it, its artifacts or its worktree. Required verification is independent of optional experimentation.

Acceptance: complete the configured default workflow without a try invocation or view; distinguish uncommitted shared edits from verified committed content; refuse publication outside held scope.
