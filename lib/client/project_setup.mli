val ensure_local_excludes : unit -> unit
(** Idempotently add local Studio runtime files (`/.studio-log`, `/.studio-token`) to the active
    repository's `.git/info/exclude` without modifying tracked `.gitignore`. *)

val run : operation:string option -> string list -> Json.t option
(** CLI scaffold adapter. Defaults create a project, editable instructions and a mapped offline
    replay script that the client never executes; --bare retains board-only initialization. Existing
    projects and files are never overwritten by init. Configure explicitly applies edited local
    files. An unborn source receives an empty root commit without touching its index. Completed
    scaffolds are reused on retry; partial files are retained on failure. This is not an atomic
    filesystem/board transaction. *)
