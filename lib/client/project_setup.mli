(** CLI scaffold adapter. Defaults create a project and local editable rules;
    --bare retains board-only initialization. Existing projects and files are
    never overwritten by init. Configure explicitly applies edited local files.
    An unborn source receives an empty root commit without touching its index.
    Completed scaffolds are reused on retry; partial files are retained on failure.
    This is not an atomic filesystem/board transaction. *)
val run : operation:string option -> string list -> Json.t option
