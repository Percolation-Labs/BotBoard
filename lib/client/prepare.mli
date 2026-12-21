type t = { action : Action.t; trees : (string * string) list; attached : Json.t list }

val mutation : Store.t -> Request.t -> t
(** Capture immutable inputs and resolve source revisions against the caller's pinned connection
    before a pure decision. Read-only requests are rejected. No board reference is changed here.

    Bulk file selections are sorted, deduplicated and attached to receipt identity. Empty selections
    fail. A retry with a changed selection conflicts rather than acquiring additional files. Staged
    selection requires the registered source.

    Registration/configuration validates optional [studio.json] beside the supplied project map with
    the shared Studio schema before publishing. *)
