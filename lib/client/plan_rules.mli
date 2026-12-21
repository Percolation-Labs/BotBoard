module StringSet : Set.S with type elt = string

module Holder : sig
  type t = { agent : string; card : string; attempt : string }

  val compare : t -> t -> int
end

module HolderSet : Set.S with type elt = Holder.t

type t

val split_ws : ?maxsplit:int -> string -> string list
val create : roster:StringSet.t -> source:StringSet.t -> ancestor:(string -> string -> bool) -> t
val message : t -> registered:StringSet.t -> live:HolderSet.t -> agent:string -> string -> unit
val work : t -> string -> unit
val opened : t -> bool
val design : t -> string

val reviewers : t -> string list
(** Pure shared PLAN-1 decisions. Source ancestry is supplied, never read implicitly. Conflict
    diagnostics name the expected phase, roster or attempt and recovery action. Mutable state
    belongs to this single replay, never a persisted second planning model. *)
