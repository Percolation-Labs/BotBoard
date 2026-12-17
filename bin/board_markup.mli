val get : string -> Yojson.Basic.t -> Yojson.Basic.t
(** Escaped HTML primitives shared by pure board views. Table cells are trusted markup. *)

val string : Yojson.Basic.t -> string
val value : string -> Yojson.Basic.t -> string
val list : Yojson.Basic.t -> Yojson.Basic.t list
val rows : string -> Yojson.Basic.t -> Yojson.Basic.t list
val escape : string -> string
val e : string -> Yojson.Basic.t -> string
val tag : string -> string
val code : string -> string
val table : string list -> string list list -> string
