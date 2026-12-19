val manage : base:string -> project:string -> string -> string list -> unit
(** Caller holds the local binding gate. Register, renew, release or reset the local session. *)

val run : base:string -> project:string -> string -> int
(** Check Git ownership before calling a provider and again when publishing advice. *)

val status : base:string -> Botboard.Role.t option -> Yojson.Basic.t
val managed : string -> bool

(* SESSION-1. A registration may start from a private existing session.
    The first successful resume must preserve its ID. *)
