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

type t =
  | Project of Domain.project
  | Configure of Domain.project
  | Configure_purge of Domain.project * string list
  | Agent of Domain.agent
  | Create of new_card
  | Claim of actor * string option
  | Work of work
  | Acquire of acquisition
  | Acquire_files of holder * string list
  | Evidence of report
  | Reopen of actor * string * string
  | Correct_evidence of string * string * string * Domain.outcome * string
  | Coordinate of string * Role.command
  | Message of message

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

let event_kind = function
  | Project _ -> Project_registered
  | Configure _ | Configure_purge _ -> Project_configured
  | Agent _ -> Agent_registered
  | Create _ -> Card_created
  | Claim _ -> Card_claimed
  | Work { change = Wait _; _ } -> Card_waited
  | Work { change = Resume; _ } -> Card_resumed
  | Work { change = Renew; _ } -> Lease_renewed
  | Work { change = Checkpoint _; _ } -> Checkpoint_created
  | Work { change = Finish _; _ } -> Card_finished
  | Acquire _ | Acquire_files _ -> Resource_acquired
  | Evidence _ -> Check_recorded
  | Reopen _ -> Card_reopened
  | Correct_evidence _ -> Evidence_corrected
  | Coordinate _ -> Coordinator_changed
  | Message _ -> Message_sent

let event_name = function
  | Project_registered -> "project.registered"
  | Project_configured -> "project.configured"
  | Agent_registered -> "agent.registered"
  | Card_created -> "card.created"
  | Card_claimed -> "card.claimed"
  | Card_waited -> "card.waited"
  | Card_resumed -> "card.resumed"
  | Lease_renewed -> "lease.renewed"
  | Checkpoint_created -> "checkpoint.created"
  | Card_finished -> "card.finished"
  | Resource_acquired -> "resource.acquired"
  | Check_recorded -> "check.recorded"
  | Card_reopened -> "card.reopened"
  | Evidence_corrected -> "evidence.corrected"
  | Coordinator_changed -> "coordinator.changed"
  | Message_sent -> "message.sent"
