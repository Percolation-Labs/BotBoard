val execute : operation:string option -> Request.t -> Response.t
(** Execute a typed request; mutations retain stable v0 operation receipts. Raises Fault.E for
    invalid input, conflicts or IO/publication uncertainty. *)

val snapshot : unit -> Response.snapshot

val run : operation:string option -> string list -> Json.t
(** Compatibility adapter for normalized CLI arguments and v0 JSON output. *)
