(** Run from the trusted project root after authorizing the caller. *)

type mode = Archive | Worktree

type command = {
  argv : string list;
  cwd : string;
  timeout_seconds : int;
  mode : mode;
}

val read : string -> Yojson.Safe.t Lwt.t
(** RUN-1. Local board status. Rejects on transport or decoding errors. *)

val run : project:string -> commit:string -> check:string -> (string * string) Lwt.t
(** RUN-2 and RUN-3. Requires exact HEAD and a HERE-2 name. Archives committed
    source, executes one fixed check and submits evidence for the active studio
    exercise. Returns passed, failed or unrecorded with a public detail.
    Reconcile uncertain writes before retrying. *)

val run_command :
  command:command ->
  project:string ->
  commit:string ->
  check:string ->
  (string * string) Lwt.t
(** STUDIO-EDGE-CHECK-1. Requires exact HEAD. Executes a project-declared check
    from committed [.botboard/studio.json] in an isolated [git archive] (or
    clean worktree when [mode = Worktree]), captures bounded output, and
    records evidence on the active studio exercise card if present (otherwise
    returning the local pass/fail result with an explicit unrecorded-on-board
    note). *)
