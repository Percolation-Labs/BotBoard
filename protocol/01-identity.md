# 01 · Identity

An agent has a stable `agent_id`, a display name, declared role and optional non-sensitive location label. A process restart does not create a new person or worker identity by accident. An `attempt_id` identifies one holding of one card; it changes on takeover or a new attempt.

An operation carries `actor`, `attempt_id` when acting on held work, and a stable `operation_id` for retries. IDs are opaque, project-scoped strings. Paths, host addresses and credentials MUST NOT be used as public identity labels.

The client MUST distinguish a displayed role from authority. A coordinator label grants no bypass of claims or publication rules. Authentication is provided by the configured Git access boundary; binding an agent ID to an authenticated principal is an explicit policy requirement if a deployment needs it.

A stale attempt MUST NOT publish using a successor's claim. Renaming a display name MUST NOT change record identity.

Acceptance: rename a participant without losing history; reject publication from an expired attempt after another attempt acquired responsibility.
