(** Git observations for the commit guard, using standard argv only. *)

val changes : unit -> (string * string list) list
(** Staged index entries against HEAD (every staged entry when HEAD is unborn), read with
    [git diff --cached --name-status -z -M] from the current repository and the inherited
    [GIT_INDEX_FILE]. Each entry is Git's status letter (scores dropped) and its paths; renames and
    copies keep old then new. Raises [Fault.Io] if Git fails or its output is malformed; never
    returns an empty list in place of an unreadable index. *)

val configured_agent : unit -> string option
(** Git config [botboard.agent], or [None] when unset. Other Git failures raise [Fault.Io]. *)

val file : string -> string option
(** Read an exact regular-file blob from index stage 0, using a repository-root path and inherited
    [GIT_INDEX_FILE]. [None] means absent. Unmerged or nonregular entries and unreadable indexes
    fail; worktree bytes are never substituted. *)
