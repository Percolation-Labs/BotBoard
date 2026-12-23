(** Pure commit-guard decision (C2 commit-time slice, SHARED-TREE-1). Given one accepted snapshot
    and the staged index entries, decide whether every staged path belongs to a registered module
    and is held as a [file] resource by any live attempt in the project. Under the society-of-mind
    shared-tree model, staged files from another live agent are legally committable; only unheld or
    unmapped paths are refused. Lease expiry does not matter: a holder keeps authority until another
    claim is accepted. No IO, clock or Git access. *)

type change = { status : string; paths : string list }
(** One staged entry: Git's name-status letter (A, M, D, R, C, T, U, X) and its paths. Renames and
    copies list the old path, then the new path; both are checked. *)

type reason =
  | Held of { module_name : string; card : string; attempt : string; agent : string }
  | Not_held of { module_name : string }
      (** Mapped to a module but not held by any live attempt in this project. *)
  | Unmapped  (** Belongs to no registered module; the project map must be updated first. *)

type checked = { path : string; status : string; reason : reason }

val live : Domain.card -> Domain.holding option
(** The single place where a card's holding counts as live: a [Doing] or [Waiting] card's current
    holding, expired or not. Callers must not test holdings elsewhere. *)

val decide :
  Domain.t -> project:string -> agent:string -> change list -> (checked list, checked list) result
(** [Ok checked] when every path is [Held] by a live attempt (an empty index passes).
    [Error refused] lists each path that is [Not_held] or [Unmapped], in staged order. Raises
    [Fault.Invalid] for an unknown project or an agent not registered in that project. *)
