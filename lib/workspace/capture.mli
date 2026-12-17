(** Capture regular files only; reject symlinks and paths outside the root. *)
val directory : string -> string
val bundle : string -> string
val checkpoint : string -> string

(** Export a draft to a newly created directory; never overwrite shared source. *)
val restore : string -> string -> unit
