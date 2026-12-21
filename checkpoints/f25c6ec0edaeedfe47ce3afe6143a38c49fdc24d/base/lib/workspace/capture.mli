val directory : string -> string
(** Capture regular files and directories, including empty directories; reject symlinks. *)

val bundle : string -> string

val checkpoint : base:string -> string -> string
(** Capture a draft with the exact source commit already validated by the caller. Never re-read HEAD
    during capture. *)

val restore : string -> string -> unit
(** Export a draft to a new directory, preserving empty directories and executable modes. Existing
    destinations (including dangling symlinks) are conflicts. Failed exports retain partial files
    for inspection; retry into a new destination. *)
