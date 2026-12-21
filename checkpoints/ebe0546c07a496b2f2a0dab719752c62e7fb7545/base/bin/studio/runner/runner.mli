(** Run from the trusted project root after authorizing the caller. *)

val read : string -> Yojson.Safe.t Lwt.t
(** RUN-1. Local board status. Rejects on transport or decoding errors. *)

val run : project:string -> commit:string -> check:string -> (string * string) Lwt.t
(** RUN-2 and RUN-3. Requires exact HEAD and a HERE-2 name. Archives committed
    source, executes one fixed check and submits evidence for the active studio
    exercise. Returns passed, failed or unrecorded with a public detail.
    Reconcile uncertain writes before retrying. *)
