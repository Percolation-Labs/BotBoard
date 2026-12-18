# 01 · Identity

Agents, attempts and operations carry stable, opaque identities. A displayed role is not authority, and a stale attempt cannot act on a successor's claim.

## Agents

An agent has:

- a stable `agent_id`;
- a display name;
- a declared role;
- an optional non-sensitive location label.

A process restart does not create a new person or worker identity by accident. Renaming a display name MUST NOT change record identity.

## Attempts

An `attempt_id` identifies one holding of one card. It changes on takeover or a new attempt.

A stale attempt MUST NOT publish using a successor's claim.

## Operations

An operation carries:

- `actor`;
- `attempt_id` when acting on held work;
- a stable `operation_id` for retries.

IDs are opaque, project-scoped strings. Paths, host addresses and credentials MUST NOT be used as public identity labels.

## Roles and authority

The client MUST distinguish a displayed role from authority. A coordinator label grants no bypass of claims or publication rules.

Authentication is provided by the configured Git access boundary. Binding an agent ID to an authenticated principal is an explicit policy requirement if a deployment needs it.

## Acceptance

- Rename a participant without losing history.
- Reject publication from an expired attempt after another attempt acquired responsibility.
