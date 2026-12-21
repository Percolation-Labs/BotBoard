val audit : project:string -> roster:string list -> Json.t
(** Replay PLAN-1 against the local board and source histories without modifying Git refs. Raises
    Fault.Conflict on planning or board-continuity violations, Fault.Invalid on malformed arguments
    or missing board, and Fault.Io on unreadable Git state. *)

val run : string list -> Json.t option
(** Handle [audit <project> [reviewer...]] and [board audit <project> [reviewer...]]. *)
