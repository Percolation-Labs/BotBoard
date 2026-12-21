val check : Domain.t -> unit
(** Validate the v0 snapshot's identities, references and live authority. Historical evidence may
    belong to an earlier attempt; pinned policy/bundle need not match the project's current
    selection. Raises Fault.Invalid. This checks consistency, not authenticity or existence of Git
    objects. *)
