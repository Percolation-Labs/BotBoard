type project_files = { project : string; bundle_dir : string; map_file : string }
type export = { project : string; destination : string }
type restore = { project : string; card : string; destination : string }

type t =
  | Init of string option
  | Status
  | Guide of string * string
  | Messages of string
  | Restore of restore
  | Bundle of export
  | Register of project_files
  | Configure of project_files
  | Agent of Domain.agent
  | Create of Action.new_card
  | Claim of Action.actor
  | Renew of Action.holder
  | Wait of Action.holder * string
  | Resume of Action.holder
  | Hand_back of Action.holder * string
  | Finish of Action.holder * string
  | Acquire of Action.acquisition
  | Evidence of Action.report
  | Coordinate of string * Role.command
  | Message of Action.message  (** Parse normalized legacy/grouped CLI arguments at the boundary. *)

val parse : string list -> t

val arguments : t -> string list
(** Preserve the existing v0 receipt identity for every request. *)
