# Proposed Git layout

Draft 0.1. The board is one configurable Git ref whose tree holds the current event, current state records, registered bundles and checkpoints. It is updated through Git plumbing, never checked out over source files.

## Board ref

The name of the board ref is configurable; the initial default is `refs/heads/botboard`.

The initial implementation uses one authoritative board ref.

- Sharding is deferred until measurements show it is needed.
- There is no multi-ref atomicity assumption.
- A future optional signal ref has replaceable content and is never a prerequisite for normal transitions.

## Tree of one board commit

```text
# Tree of one board commit
event.json                          # this commit's canonical event
board.json                          # format/version and board identity
bundles/<tree-oid>/                  # immutable registered bundle contents
projects/<project-id>/
  project.json                      # selected bundle and source repository binding
  surface.json                      # module/file/dependency/resource map
  agents/<agent-id>.json
  cards/<card-id>.json
  attempts/<attempt-id>.json
  messages/<message-id>.json         # durable addressable messages / needs
  acknowledgments/<ack-id>.json      # delivery acknowledgment, not action success
  evidence/<evidence-id>.json        # exact verification/delivery/acceptance facts
  effects/<operation-id>.json        # shared prepared/reconciled effect facts
  claims/<claim-id>.json
  checkpoints/<checkpoint-id>/
    manifest.json
    base/...
    published/...
    draft/...
    evidence.json
  operations/<operation-id>.json    # retry receipt
```

## Current state and history

Each commit replaces `event.json` with its own event and updates the resulting state records. Previous events remain in Git history.

Readers use the current tree for current state and history for transitions; they do not replay the entire history for every claim.

## IDs and paths

- IDs are validated opaque path components.
- Resource paths are project-relative POSIX paths, kept inside records and validated before filesystem use.

The exact encoding/length rules are part of the first schema implementation, not an excuse to interpolate untrusted IDs into shell commands.

## Checkpoints, bundles and source code

Checkpoints and bundles are ordinary reachable subtrees.

Source code may live on another ref or repository. Evidence MUST identify both repository identity and exact commit/content, rather than assume an ambiguous HEAD.
