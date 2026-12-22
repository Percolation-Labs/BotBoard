val run : operation:string option -> string list -> Json.t option
(** Handle [bb ci break PROJECT KIND CARD AGENT COMMIT DETAIL] and [bb ci breaks PROJECT].
    CI-BREAK-1: records durable [ci.break.v1] events on the board so aggressive rebase-CI failures
    remain queryable for root-cause learning. *)
