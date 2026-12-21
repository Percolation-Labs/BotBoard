val audit : project:string -> roster:string list -> Json.t
(** Replay PLAN-1 against the local board and source histories without modifying Git refs. Raises
    Fault.Conflict on planning or board-continuity violations, Fault.Invalid on malformed arguments
    or missing board, and Fault.Io on unreadable Git state. Planning failures identify the offending
    operation; an unknown source reference includes its commit ID. No historical waiver is applied.
*)

val run : string list -> Json.t option
(** Handle [audit <project> [reviewer...]] and [board audit <project> [reviewer...]]. *)

val preflight : project:string -> parent:string -> state:Domain.t -> Action.message -> unit
(** Validate a new planning submission against the same accepted parent and snapshot used by
    publication. Receipt replay must precede this check. Live checks cover the current effective
    planning cycle; full historical work-order audit remains strict and separate. *)
