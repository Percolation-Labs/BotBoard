type project_files = { project : string; bundle_dir : string; map_file : string }
type project_map = { project : string; map_file : string }
type export = { project : string; destination : string }
type restore = { project : string; card : string; destination : string }

type files =
  | Named of string list
  | Staged
  | Module of string
      (** [Staged] observes the same index paths as the commit guard, including both rename
          endpoints. [Module] selects the registered module's exact file inventory, not its
          contract. Neither selector changes the index or grants additional card scope. *)

type t =
  | Init of string option
  | Status
  | Guide of string * string
  | Messages of string
  | Restore of restore
  | Bundle of export
  | Register of project_files
  | Configure of project_files
  | Configure_purge of project_files
  | Configure_map of project_map
  | Configure_map_purge of project_map
  | Agent of Domain.agent
  | Create of Action.new_card
  | Claim of Action.actor
  | Renew of Action.holder
  | Wait of Action.holder * string
  | Resume of Action.holder
  | Hand_back of Action.holder * string
  | Finish of Action.holder * string
  | Acquire of Action.acquisition
  | Acquire_files of Action.holder * files
  | Evidence of Action.report
  | Reopen of Action.actor * string * string
  | Correct_evidence of string * string * string * Domain.outcome * string
  | Coordinate of string * Role.command
  | Message of Action.message  (** Parse normalized legacy/grouped CLI arguments at the boundary. *)

val parse : string list -> t

val arguments : t -> string list
(** Preserve the existing v0 receipt identity for every request. *)
