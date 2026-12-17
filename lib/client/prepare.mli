type t = { action : Action.t; trees : (string * string) list; attached : Json.t list }

val mutation : Store.t -> Request.t -> t
(** Capture immutable inputs and resolve source revisions against the caller's pinned connection
    before a pure decision. Read-only requests are rejected. No board reference is changed here. *)
