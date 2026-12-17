type result = { state : Domain.t; output : Json.t }
(** Pure decisions over a validated snapshot. Prepared commit/tree values come from the effect
    adapter; this module performs no Git or filesystem work. *)

val apply : operation:string -> Action.t -> Domain.t -> result
val find_card : Domain.t -> string -> string -> Domain.card
