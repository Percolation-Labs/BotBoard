type kind =
  | Rebase_conflict
  | Post_rebase_fail
  | Main_broken
  | Flaky_check
  | Purge_blocked
  | Boundary_escape
  | Promise_breach
type entry = { kind : kind; card : string; commit : string; detail : string }

val valid_kinds : string list
val kind_of_string : string -> kind
val kind_name : kind -> string
val is_ci_break : string -> bool
val format : entry -> string

val parse : string -> entry
(** Parse a [ci.break.v1 KIND CARD COMMIT DETAIL] message body. Raises [Fault.Conflict] if
    malformed. *)

val validate : state:Domain.t -> project:string -> target:string -> text:string -> entry
(** CI-BREAK-1: validate a public [ci.break.v1] event against project cards and exact commit format.
*)

val json : operation:string -> actor:string -> entry -> Json.t
