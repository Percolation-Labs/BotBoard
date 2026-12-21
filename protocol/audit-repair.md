# Explicit audit and delivery correction

This contract defines the narrow correction surface for local trusted Git boards.
Agent IDs identify declared participants; they are not authenticated human approvals.
Registered project agents may correct current status optimistically, with an explicit
reason. Correction never manufactures a passed check or planning agreement.

## REPAIR-1: reopen a delivery

`bb card reopen PROJECT CARD AGENT EXPECTED_DELIVERY_COMMIT REASON` appends an
operation that changes a Done card to Open. The prepared commit is a full source
commit. The card must still be Done at that delivery commit; an active attempt or
changed delivery conflicts. Preserve existing checkpoint, evidence and receipts;
clear no historical record. The new reason names the actor and correction reason.
A new claim creates a new attempt and must earn its own required check evidence.

The active-card cap controls creation of new cards. It cannot prevent restoring
truthful Open status for an existing delivery. Reopening grants no file holds and
does not bypass the ordinary claim or finish rules.

## REPAIR-2: correct an overstated check

`bb check correct PROJECT AGENT EVIDENCE_OPERATION failed|skipped REASON` targets
an accepted evidence operation in that project. Its immutable receipt identifies
the card, attempt, resolved source commit, check and original outcome. The target
must be the latest recorded evidence receipt for that exact identity, and its
current report must still be Passed. A newer receipt supersedes the target even
when the reported values are identical. Empty reasons and Passed corrections are
invalid; stale targets conflict.

The correction replaces the current outcome with Failed or Skipped. If the card
is Done and its latest accepted finish receipt names both that evidence attempt
and that commit, reopen it atomically. Otherwise preserve the card's current
status and holding, including any subsequent active attempt or delivery. Return
whether reopening occurred. The original check, finish and operation receipts
remain in Git history and state receipts. Replaying the original operation ID
returns its original historical result; clients inspect current state for current
status. A fresh pass requires the ordinary live-holder check operation.

This operation corrects current evidence; it does not rewrite when work happened
or erase a historical planning violation. Planning-message retraction remains
explicit, attributable to its original sender and limited to planning messages.

## Pure correction interface

The protocol helper performs no Git, clock, filesystem or network operations:

```ocaml
val reopen :
  Domain.t -> Action.actor -> commit:string -> reason:string -> Domain.t * Json.t

val correct :
  Domain.t -> project:string -> actor:string -> receipt:string ->
  outcome:Domain.outcome -> reason:string -> Domain.t * Json.t
```

Prepared actions are `Reopen of actor * string * string` and
`Correct_evidence of string * string * string * Domain.outcome * string`.
The adapter resolves the reopen source commit; the pure helper validates actor
registration, receipt identity and state transitions. Unknown participants,
malformed targets and unsupported outcomes are typed invalid-argument errors;
stale evidence or delivery state is a conflict. Refusal changes no state.

## PLAN-PREFLIGHT-1: validate before publication

The native full-history audit and live planning preflight share one pure phase,
roster and live-holder rule implementation. The effect adapter supplies source
reachability/ancestry, registered agents and live holders explicitly.

```ocaml
val preflight :
  project:string -> parent:string -> state:Domain.t -> Action.message -> unit

val read_at : project:string -> tip:string -> Plan_history.record array
```

`Plan_audit.preflight` runs inside `Client.mutate` after receipt lookup and against
the same pinned board parent and state used for publication. Ordinary messages
are unaffected. Structured `bb plan` commands and raw `plan.v1` messages use the
same check; the adapter alone cannot bypass or race this boundary. Source
references must resolve to full reachable commits. Design reviewers must be
registered, distinct and match any explicitly supplied audit roster.

Live preflight validates the most recent effective unretracted schematic cycle.
An unfinished current cycle cannot be silently discarded by a new schematic; it
requires explicit correction. Retracting a message uses the existing retraction
rules. Earlier full-history violations remain visible to `bb board audit`; live
preflight is not a historical waiver. Audit diagnostics identify the offending
operation and explain the expected phase, holders or missing reviewers and a
valid next action. No automatic agreement, reviewer impersonation or implicit
owner override is permitted.

## Verification boundaries

Native regressions cover correction after finish, stale identical replacement
receipts, cross-project targets, active subsequent attempts, same-commit later
deliveries, correction at the creation cap and forbidden pass promotion. They
also check preservation of historical receipts. Planning checks cover absent or
stale agreements, invalid reviewer rosters, raw-message parity, same-parent
publication, explicit retraction and unchanged strict historical audit failure.
