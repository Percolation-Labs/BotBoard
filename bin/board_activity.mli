(** Human-readable summaries of accepted v0 requests. Unknown operations retain
    their recorded command. All stored strings are escaped; raw receipts remain
    available in expandable details. *)
val render : string -> Yojson.Basic.t list -> string
