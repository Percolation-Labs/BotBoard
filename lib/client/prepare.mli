type t = { action : Action.t; trees : (string * string) list; attached : Json.t list }

val mutation : Request.t -> t
(** Capture immutable inputs and resolve source revisions before a pure decision. Read-only requests
    are rejected. No board reference is changed here. *)
