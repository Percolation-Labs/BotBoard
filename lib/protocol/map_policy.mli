val validate_update :
  purged:string list -> Domain.t -> old:Domain.project -> next:Domain.project -> unit
(** MAP-ADD-1 / PURGE-1: enforce additive map evolution during active attempts while allowing
    explicitly verified, unheld deleted files in [purged] to be removed. *)
