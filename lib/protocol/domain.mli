type policy = Commit | Verified | Central
type resource_kind = File | Contract
type outcome = Passed | Failed | Skipped
type card_state = Open | Doing | Waiting | Done

type project = {
  id : string;
  source : string;
  bundle : string;
  modules : (string * string list) list;
  policy : policy;
  cap : int;
  lease : int option;
      (** [claim_lease_seconds]; [None] when the setting is absent, so the default applies to new
          attempts and older encodings round-trip unchanged. *)
}

type agent = { project : string; id : string; name : string; model : string option }
(** Model is a self-reported label; absence means undeclared. *)

type lease = { seconds : int; expires_at : int }
(** An attempt's pinned lease length and its expiry as integer Unix seconds. The attempt is expired
    at an observed time [now] iff [now >= expires_at]. *)

type holding = {
  model : string option;  (** Pinned at claim; later profile edits never relabel an attempt. *)
  agent : string;
  attempt : string;
  bundle : string;
  policy : policy;
  lease : lease option;
      (** [None] only for format-0 attempts accepted before claim leases; they never expire. *)
  base_commit : string option;
      (** Source commit HEAD recorded when the attempt was claimed; [None] for earlier attempts. *)
}

type card = {
  project : string;
  id : string;
  title : string;
  acceptance : string;
  modules : string list;
  status : card_state;
  holding : holding option;
  checkpoint : string option;
  reason : string;
}

type resource = {
  project : string;
  card : string;
  attempt : string;
  kind : resource_kind;
  name : string;
}

type evidence = {
  project : string;
  card : string;
  attempt : string;
  commit : string;
  check : string;
  outcome : outcome;
}

type message = { id : string; project : string; actor : string; target : string; text : string }
type receipt = { id : string; request : string; result : Json.t }

type t = {
  projects : project list;
  agents : agent list;
  cards : card list;
  resources : resource list;
  evidence : evidence list;
  messages : message list;
  receipts : receipt list;
}

val empty : t
val id : string -> unit
val oid : string -> unit
val path : string -> unit
val policy_name : policy -> string
val policy : string -> policy

val default_lease_seconds : int
(** Lease applied to new attempts when a project has no [claim_lease_seconds] (3600). *)

val lease_seconds : int -> int
(** Validate a lease length: 60 to 2592000 seconds, otherwise [Invalid]. *)

val project_input : string -> string -> string -> Json.t -> project
val state_name : card_state -> string
val card_state : string -> card_state
val resource_kind_name : resource_kind -> string
val resource_kind : string -> resource_kind
val outcome_name : outcome -> string
val outcome : string -> outcome

val model_name : string -> unit
(** Validate a self-reported model label: nonblank, at most 128 bytes, no ASCII controls. *)
