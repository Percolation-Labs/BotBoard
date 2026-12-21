type result = { state : Domain.t; output : Json.t }
(** Pure decisions over a validated snapshot. Prepared commit/tree values come from the effect
    adapter; this module performs no Git or filesystem work. *)

val apply : operation:string -> now:int -> Action.t -> Domain.t -> result
(** [now] is the client's observed time in integer Unix seconds. It sets new leases and decides
    expiry (see {!Lease}); claim and renew results record it through [expires_at].

    [Acquire_files] returns one decision for the whole set or raises [Fault.Conflict] with all
    conflicting paths. It never returns a partial acquisition. *)

val find_card : Domain.t -> string -> string -> Domain.card
