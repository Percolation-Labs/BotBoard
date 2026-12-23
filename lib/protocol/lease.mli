(** Claim liveness (C3, v0 slice). Pure decisions over an observed time [now], in integer Unix
    seconds supplied by the client boundary. This module reads no clock and performs no effects.

    An attempt with a lease is expired at [now] iff [now >= expires_at]. Expiry is forgiving: the
    holder keeps full authority until another claim is accepted, and expiry only permits that claim.
    Attempts accepted before leases existed ([lease = None]) never expire and cannot be claimed
    again. Timestamps order nothing and fence no filesystem write; accepted board ancestry orders
    decisions. *)

val grant : now:int -> Domain.project -> Domain.lease
(** A new attempt's lease: the project's [claim_lease_seconds] (or {!Domain.default_lease_seconds})
    pinned for the attempt, expiring at [now + seconds]. *)

val expired : now:int -> Domain.holding -> bool

val renew : now:int -> Domain.holding -> Domain.holding
(** Extend the lease to [now + seconds] with its pinned length, whether or not it has expired.
    [Conflict] when the attempt predates leases. *)

val reclaim :
  now:int ->
  operation:string ->
  agent:string ->
  model:string option ->
  base_commit:string option ->
  Domain.project ->
  Domain.card ->
  Domain.holding
(** The successor holding for [agent] on a doing/waiting card whose current attempt is expired at
    [now]. The new attempt ID is [operation]; it pins the project's current bundle, finish policy
    and lease, and the supplied self-reported [model]. [Conflict] for open/done cards, live attempts
    or attempts without a lease. Agent registration is checked by the caller. *)
