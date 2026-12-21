val describe : string -> Json.t
(** Read the declared agreement from an immutable bundle. Return declared, not_declared or invalid
    status, with an explicit diagnostic for invalid references. No writes or inferred policy. *)
