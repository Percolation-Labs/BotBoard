type actor = { project : string; card : string; agent : string }
type holder = { actor : actor; attempt : string }

type new_card = {
  project : string;
  card : string;
  title : string;
  acceptance : string;
  modules : string list;
}

type change = Wait of string | Resume | Renew | Checkpoint of string | Finish of string
type work = { holder : holder; change : change }
type acquisition = { holder : holder; kind : Domain.resource_kind; name : string }
type report = { holder : holder; commit : string; check : string; outcome : Domain.outcome }
type message = { project : string; actor : string; target : string; text : string }

type event_kind =
  | Project_registered
  | Project_configured
  | Agent_registered
  | Card_created
  | Card_claimed
  | Card_waited
  | Card_resumed
  | Lease_renewed
  | Checkpoint_created
  | Card_finished
  | Resource_acquired
  | Check_recorded
  | Card_reopened
  | Evidence_corrected
  | Coordinator_changed
  | Message_sent

type t =
  | Project of Domain.project
  | Configure of Domain.project
  | Configure_purge of Domain.project * string list
      (** PURGE-1: configure a project map while explicitly pruning deleted, unheld file paths
          during active attempts. Reassigned paths, existing files and held resources still fail. *)
  | Agent of Domain.agent
  | Create of new_card
  | Claim of actor * string option
  | Work of work
  | Acquire of acquisition
  | Acquire_files of holder * string list
      (** One nonempty file set, acquired atomically using ordinary acquisition rules. Duplicates
          are ignored. Any conflict rejects the entire set and names each conflicting path; no
          partial decision is returned. *)
  | Evidence of report
  | Reopen of actor * string * string
  | Correct_evidence of string * string * string * Domain.outcome * string
  | Coordinate of string * Role.command
  | Message of message

val event_kind : t -> event_kind
val event_name : event_kind -> string
