(** Shared hardened filesystem, Git subprocess, and board-event helpers for Studio and extensions. *)

module Fs : sig
  val read_regular_capped : ?limit:int -> string -> string option
  (** Read a regular (non-symlink) file up to [limit] bytes (default 512 KiB). Returns [None] on
      symlinks, directories, oversized files, or I/O errors. *)

  val ensure_private_dir : string -> (unit, string) result
  (** Create a [0o700] directory if absent and verify it is a non-symlink directory owned by the
      current UID with no group/other permissions. *)

  val remove_tree : string -> unit
  (** Recursively remove a directory tree without following symlinks. *)
end

module Git : sig
  type batch_entry = Blob of string | Missing | Other

  val bb_bin : unit -> string
  (** Resolve the active [bb] binary from [BB_BIN], falling back to ["bb"]. *)

  val capture :
    ?timeout:float ->
    ?cwd:string ->
    ?limit:int ->
    string ->
    string list ->
    (string, string) result Lwt.t
  (** Run a subprocess with [/dev/null] stdin/stderr, bounded stdout (terminating immediately on
      cap), and strict [WEXITED 0] check. *)

  val run :
    ?timeout:float -> ?cwd:string -> ?limit:int -> string list -> (string, string) result Lwt.t
  (** Run [git -c core.quotepath=false ...] through {!capture}. *)

  val run_truncated :
    ?timeout:float ->
    ?cwd:string ->
    ?limit:int ->
    string list ->
    (string * bool, string) result Lwt.t
  (** Run [git -c core.quotepath=false ...] returning [(stdout, was_truncated)] and terminating
      cleanly when hitting [limit]. *)

  val resolve_commit : ?timeout:float -> ?cwd:string -> string -> (string, string) result Lwt.t
  (** Reject leading-dash/control-char revisions and resolve via
      [git rev-parse --verify --end-of-options <rev>^{commit}] to a canonical 40/64-hex OID. *)

  val cat_file_batch :
    ?timeout:float ->
    ?cwd:string ->
    ?limit:int ->
    string list ->
    (batch_entry list, string) result Lwt.t
  (** Safely batch-read Git objects with [/dev/null] stderr, bounded stdout, and typed parsing for
      blobs, non-blob objects (trees/commits/tags), and missing entries. *)
end

module Board_events : sig
  val event_kind : string list -> string
  val ci_break_kind : string list -> string option
  val request_project : string list -> string
  val utf8_prefix : int -> string -> string
end
