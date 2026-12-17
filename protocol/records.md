# Record dictionary

Draft field contract. Serialization schemas and OCaml types remain unimplemented. Use JSON objects with UTF-8 strings, explicit versions, exact content IDs and UTC timestamps. No secret or machine-local path belongs in a shared record.

| Record | Required conceptual fields |
| --- | --- |
| Board | format version, stable board ID. |
| Project | project ID, source repository identity, selected working-protocol tree, registration acceptance. |
| Agent | stable ID, display name, declared role; optional location label. |
| Card | ID, title, acceptance, permitted modules, status; holder/attempt when held; current checkpoint when present. |
| Claim | ID, card, agent, attempt, resource kind and identity, accepted renewal, expiry. |
| Event | protocol version, operation ID, project, kind, actor, expected board commit, observed time, typed payload; attempt when relevant. |
| Operation receipt | operation ID, canonical request identity, result; stored in the same accepted commit. |
| Evidence | repository/content identity, provider/version, check identity and scope, outcome; no inference from a generic pass flag. |
| Checkpoint | ID, card, attempt, pinned bundle tree, captured base and file manifest, deletions/modes, exact evidence references. |
| Working-protocol registration | bundle tree ID, accepted-by actor, operation ID. |

Invariants: current records agree with the operation that created them; held resources refer to a live card attempt; evidence names the content checked; referenced recovery bytes and pinned bundles remain reachable; completion cannot silently discard unique work.

Expiry uses an agreed project policy and a documented clock assumption. A trusted time source or tolerated clock-skew strategy is an unresolved design item for the first claim implementation. Do not promise partition-safe ownership from timestamps alone.

Unknown protocol major versions are rejected for mutation. Additive compatibility rules, canonical request identity encoding, complete kind payloads and exact ID syntax must be fixed in versioned schemas before corresponding operations ship.
