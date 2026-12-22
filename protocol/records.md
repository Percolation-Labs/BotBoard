# Record dictionary

Draft field contract for the records stored on the board. Serialization schemas and OCaml types remain unimplemented.

## Encoding rules

- Use JSON objects with UTF-8 strings, explicit versions, exact content IDs and UTC timestamps.
- No secret or machine-local path belongs in a shared record.

## Records

| Record | Required conceptual fields |
| --- | --- |
| Board | format version, stable board ID. |
| Project | project ID, source repository identity, selected working-protocol tree, registration acceptance. |
| Agent | stable ID, display name, declared role; optional location label. |
| Card | ID, title, acceptance, permitted modules, status; holder/attempt when held; current checkpoint when present. |
| Attempt | ID, card, agent, pinned bundle tree, accepted start/renewal, expiry, lifecycle disposition. |
| Claim | ID, card, agent, attempt, resource kind and identity, accepted renewal, expiry. |
| Event | protocol version, stable `event_kind`, operation ID, project, actor, expected board commit, observed time, canonical request payload; attempt when relevant. |
| Operation receipt | operation ID, canonical request identity, result; stored in the same accepted commit. |
| Message | ID, kind, actor, target/broadcast, body, related card/attempt when applicable; explicit reply/need resolution references. |
| Reader acknowledgment | Reader ID, message ID, delivery acknowledgment; action outcome is a separate message. |
| Workspace effect | Operation ID, attempt, exact bases/targets, prepared/applied/reconciled status and recovery disposition; machine-local paths stay local. |
| Evidence | repository/content identity, provider/version, check identity and scope, outcome; no inference from a generic pass flag. |
| Checkpoint | ID, card, attempt, pinned bundle tree, captured base and file manifest, deletions/modes, exact evidence references. |
| Working-protocol registration | bundle tree ID, accepted-by actor, operation ID. |

## Invariants

- Current records agree with the operation that created them.
- Held resources refer to a live card attempt.
- Evidence names the content checked.
- Referenced recovery bytes and pinned bundles remain reachable.
- Completion cannot silently discard unique work.

## Expiry and clocks

Expiry uses an agreed project policy and a documented clock assumption.

A trusted time source or tolerated clock-skew strategy is an unresolved design item for the first claim implementation. Do not promise partition-safe ownership from timestamps alone.

## Versions and compatibility

Unknown protocol major versions are rejected for mutation.

These must be fixed in versioned schemas before corresponding operations ship:

- additive compatibility rules;
- canonical request identity encoding;
- complete kind payloads;
- exact ID syntax.

## Typed ownership

Domain records and boundary errors have one typed owner. Serialization is derived from or checked against that definition.

A dictionary of ad hoc JSON fields in each adapter is not an interface.

Concrete types/codecs and compatibility vectors are C1, not an invitation to add a second schema framework. See the [closure register](contract-closure.md).

The format-0 event vocabulary and the distinction between durable, Git-derived
and unavailable experiment observations are in
[experiment-events.md](experiment-events.md).
