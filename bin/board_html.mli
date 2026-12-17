(** Self-contained, script-free snapshot. Every stored value is HTML-escaped. *)
val render : generated_at:string -> Yojson.Basic.t -> string
