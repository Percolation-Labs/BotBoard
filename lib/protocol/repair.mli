val reopen : Domain.t -> Action.actor -> commit:string -> reason:string -> Domain.t * Json.t

val correct :
  Domain.t ->
  project:string ->
  actor:string ->
  receipt:string ->
  outcome:Domain.outcome ->
  reason:string ->
  Domain.t * Json.t
(** Pure REPAIR-1/2 transitions. Registered agents may explicitly reopen the expected Done delivery
    or demote its latest Passed evidence receipt. Historical receipts are preserved. Demotion
    reopens only the matching latest finish attempt and commit; later attempts remain untouched.
    Creation caps never block truthful correction. Invalid arguments raise Fault.Invalid; changed
    state or superseded evidence raises Fault.Conflict. No effects or automatic approval. *)
