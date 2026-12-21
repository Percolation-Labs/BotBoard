val executable : string -> string
(** Resolve a path or PATH entry to its real executable path, including installed symlinks. *)

val report : string list -> bool
(** BUILD-IDENTITY-1: handle --version/--build-info using the running executable digest; return
    false without output for other commands. A build identity is not authentication. *)
