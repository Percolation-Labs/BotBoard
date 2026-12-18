# 05 · Work preparation

The core protocol describes candidate contents, their bases, their ownership and their publication state. It MUST NOT require a worktree per agent or a try view to participate.

## Default workflow

The default example bundle uses one shared working tree per workspace and small private scratch spaces per card.

- Opening copies only the necessary files.
- Put deliberately publishes finished edits.
- Code commits and verification identify exact contents.

## Separate content states

These facts are separate:

1. drafted;
2. published to the shared filesystem;
3. committed;
4. verified;
5. delivered;
6. centrally accepted.

A board state MUST NOT collapse them into one green flag. Evidence records identify content, provider, check scope and outcome.

## Paths and file metadata

Local paths are machine-local implementation details. Shared records use project-relative paths and content IDs, not another machine's absolute scratch path.

File modes, symlinks, deletions and allowed path handling need explicit validation before restore or publication.

## Optional `try`

`try` is an optional execution facility. No default state transition depends on having run it, its artifacts or its worktree.

Required verification is independent of optional experimentation.

## Acceptance

- Complete the configured default workflow without a try invocation or view.
- Distinguish uncommitted shared edits from verified committed content.
- Refuse publication outside held scope.

## Local exclusion in V1

V1 coordinates cooperating clients, not arbitrary processes with write access. A remote claim cannot physically fence a local file.

The workspace adapter must:

- serialize shared-file/index effects locally;
- revalidate authority and base contents;
- reconcile interruption.

It must not reset a shared index or stage another worker's edits.

A temporary Git index and private capture area may isolate commit construction without a new worktree. The precise local exclusion and recovery contract is C4.
