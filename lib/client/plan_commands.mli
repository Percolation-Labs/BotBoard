val run : operation:string option -> string list -> Json.t option
(** Serialize structured planning commands into ordinary durable messages. The client applies shared
    planning preflight atomically; this adapter grants no additional authority. *)
