val run : string list -> Yojson.Basic.t option
(** Local coordination commands. Only an explicit agent next may claim. *)

val notify : unit -> unit
(** Best effort after CLI success. Does not change its output or exit status. *)
