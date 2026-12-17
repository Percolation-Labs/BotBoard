# 04 · Durable transitions

Each accepted operation produces one board commit containing a canonical `event.json` and the resulting state tree. The commit message is a human summary; clients parse `event.json`, not prose. This is a deliberate clean format rather than compatibility with P8's JSON-in-message encoding.

An event includes protocol version, operation ID, project, kind, actor, optional attempt, expected prior board commit, time and typed payload. Timestamps describe observations; accepted ancestry, not wall-clock timestamps, orders decisions.

## Publication

1. Read one board commit and the applicable registered policy.
2. Validate inputs, authority, expected records and transition preconditions.
3. Build the new records and reachable contents with standard Git tools.
4. Create a candidate commit with the expected board commit as its parent.
5. Publish only if the authoritative ref still names that parent. For a local-only board use a guarded ref update; for a remote board use a normal fast-forward push of the candidate and check the result.
6. On rejection, fetch and re-evaluate against the new state. Never force-push the authoritative board to make an operation succeed.

An operation ID is stable across retries. Its canonical request identity covers the actor, project, kind and intended payload; retry metadata such as observed time and the newly read board tip is excluded. Changing the intended operation requires a new ID. State contains an operation receipt with its request identity and result. An already accepted identical request returns the existing outcome; reusing the ID for a different request fails. Persist receipts so clients do not need to scan all history for every retry. Retention/compaction is a future versioned decision, not permission to forget retry semantics silently.

A lost network response is an unknown outcome: fetch and look for the operation receipt before retrying. Error classes distinguish invalid input, unsupported version/policy, unavailable authority, stale state, remote unavailable and outcome unknown.

A board commit is atomic as a Git snapshot. Filesystem publication and code-ref changes are separate effects. They require explicit prepared/applied records and reconciliation before claiming end-to-end completion.

Acceptance: reject two stale writers, retry an accepted request without duplicating it, recover an unknown push outcome, and reconcile interruption between local file changes and board recording.
