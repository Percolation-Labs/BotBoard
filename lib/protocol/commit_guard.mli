(** Pure commit-guard decision (C2 commit-time slice). Given one accepted snapshot and the staged
    index entries, decide whether every staged path is held as a [file] resource by the current
    attempt of the named agent. Lease expiry does not matter: a holder keeps authority until another
    claim is accepted. No IO, clock or Git access. *)

type change = { status : string; paths : string list }
(** One staged entry: Git's name-status letter (A, M, D, R, C, T, U, X) and its paths. Renames and
    copies list the old path, then the new path; both are checked. *)

type reason =
  | Held of { module_name : string; card : string; attempt : string }
  | Not_held of { module_name : string; holder : string option }
      (** Mapped to a module but not held by this agent; [holder] names another live holder. *)
  | Unmapped  (** Belongs to no registered module; the project map must be updated first. *)

type checked = { path : string; status : string; reason : reason }

val live : Domain.card -> Domain.holding option
(** The single place where a card's holding counts as live: a [Doing] or [Waiting] card's current
    holding, expired or not. Callers must not test holdings elsewhere. *)

val decide :
  Domain.t ->
  project:string ->
  agent:string ->
  change list ->
  (checked list, checked list) result
(** [Ok checked] when every path is [Held] (an empty index passes). [Error refused] lists each path
    that is [Not_held] or [Unmapped], in staged order. Raises [Fault.Invalid] for an unknown project
    or an agent not registered in that project. *)
