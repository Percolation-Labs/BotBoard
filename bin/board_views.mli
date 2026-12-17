val surfaces : Yojson.Basic.t -> Yojson.Basic.t list -> Yojson.Basic.t list -> string
(** Pure protocol inspection views, using only the accepted v0 snapshot. No inferred dependency
    edges or filesystem authority. *)

val agents : Yojson.Basic.t list -> Yojson.Basic.t list -> string
val protocol : Yojson.Basic.t -> Yojson.Basic.t list -> string
val recovery : Yojson.Basic.t list -> string
