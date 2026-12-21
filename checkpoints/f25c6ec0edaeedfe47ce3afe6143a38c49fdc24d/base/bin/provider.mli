val resolve : string -> string
(** Resolve claude or codex once, at explicit registration. *)

val ask :
  directory:string ->
  program:string ->
  provider:string ->
  session:string option ->
  Yojson.Basic.t ->
  string * string
(** Return session ID and advice, or raise a local error. Never execute a model reply. *)
