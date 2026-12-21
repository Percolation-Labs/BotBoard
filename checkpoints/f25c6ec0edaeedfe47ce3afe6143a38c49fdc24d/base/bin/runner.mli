val manage : base:string -> project:string -> string -> string list -> unit
(** Caller holds the local binding gate. SESSION-1 registers a private session pointer before
    activation. Release or reset removes it. *)

val run : base:string -> project:string -> string -> int
(** Check Git ownership before calling a provider and again when publishing advice. *)

val status : base:string -> Botboard.Role.t option -> Yojson.Basic.t
val managed : string -> bool
