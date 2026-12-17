(** Execute a CLI request, with an optional stable mutation ID for retry. *)
val run : operation:string option -> string list -> Json.t
