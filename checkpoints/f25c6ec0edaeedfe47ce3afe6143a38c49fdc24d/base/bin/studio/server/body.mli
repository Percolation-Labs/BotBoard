val read : limit:int -> Dream.request -> string option Lwt.t
(** STUDIO-HTTP-1. Read at most [limit] body bytes within 30 seconds.
    Returns [None] immediately when a chunk exceeds the budget, without
    waiting for the remainder. Raises [Lwt_unix.Timeout] for a slow body.
    The caller maps these outcomes to HTTP 413 and 408 respectively. *)
