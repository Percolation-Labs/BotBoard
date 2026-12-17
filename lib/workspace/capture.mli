val directory : string -> string
(** Capture regular files only; reject symlinks and paths outside the root. *)

val bundle : string -> string
val checkpoint : string -> string

val restore : string -> string -> unit
(** Export a draft to a newly created directory; never overwrite shared source. *)
