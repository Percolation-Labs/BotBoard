type t = {
  project : string;
  provider : string;
  token : string;
  expires : int;
  cursor : string option;
  answered : string list;
}
(** Git coordination lease. Projected from accepted receipts, newest first. *)

type command =
  | Register of string
  | Renew of string
  | Release of string
  | Reply of string * string * string

val arguments : string -> command -> string list
val current : Domain.t -> string -> t option
val live : now:int -> t -> bool

val batch : Domain.t -> t -> (string * Json.t) option
(** Fingerprint and bounded project inputs. Omit prior messages and our own replies. *)

val apply : operation:string -> now:int -> Domain.t -> string -> command -> Domain.t * Json.t
(** A conflicting lease, stale token or superseded batch raises Fault.Conflict. *)
