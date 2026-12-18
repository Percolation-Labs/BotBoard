# Workspace boundary

V0 captures explicit regular-file scratch and a committed base, then restores drafts into a new private directory.

- It never edits shared source.
- Symlinks and special files are refused; changed capture is detected and retried by the caller.
- No worktrees are created.

Shared-file put, exclusion and reconciliation remain v1 contracts.
