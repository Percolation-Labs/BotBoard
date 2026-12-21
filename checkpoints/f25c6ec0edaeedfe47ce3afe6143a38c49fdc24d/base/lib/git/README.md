# Git boundary

This library is the client's only contact with Git and child processes. No Git formats or transport are reimplemented.

## Guarantees

- `Process` executes argv directly without shell interpolation.
- `Store` uses standard Git objects, exact trees composed without an index and guarded ref publication.
- Remote observations fetch exact observed object IDs without touching FETCH_HEAD or the shared index.
- Rejection and unknown outcomes are reconciled by the client.

## Modules

### Staged

`Staged` reads staged index entries with `git diff --cached --name-status -z -M` and Git config `botboard.agent`. Unreadable output is an IO failure, never an empty list.

### Process

`Process` is the sole child-process boundary, including browser launching.

- It returns separate stdout/stderr and a typed process status.
- It preserves exact bytes when requested.
- It cleans temporary streams and descriptors on failure.

### Store

`Store.publish` returns success or the original diagnostic.

The client distinguishes a moved board from a failed publication at an unchanged tip and reconciles accepted receipts after lost replies.
