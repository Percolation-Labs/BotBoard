val for_project : string -> Yojson.Safe.t -> (string -> string list)
(** Index accepted attempts once; the returned function describes a card's
    attempts and pinned models, never the current agent profile. *)
