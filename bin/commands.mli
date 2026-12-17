(** New grouped commands normalize to existing requests, preserving retry identity. *)
val normalize : string list -> string list
val help : string list -> string option
