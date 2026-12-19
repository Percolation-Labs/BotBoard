type initialized = { authority : string; initialized : bool; git_initialized : bool }
type snapshot = { authority : string; board_commit : string; state : Domain.t }
type accepted = { operation_id : string; result : Json.t }

type t =
  | Initialized of initialized
  | Guide of Json.t
  | Snapshot of snapshot
  | Messages of Domain.message list
  | Restored of string
  | Instructions of string
  | Accepted of accepted

val accepted : Json.t -> t
(** Accepted payloads retain the v0 receipt JSON exactly, including on replay. *)

val json : t -> Json.t
