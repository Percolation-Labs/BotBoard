type project_files = { project : string; bundle_dir : string; map_file : string }
type export = { project : string; destination : string }
type restore = { project : string; card : string; destination : string }

type t =
  | Init of string option
  | Status
  | Guide of string * string
  | Messages of string
  | Restore of restore
  | Bundle of export
  | Register of project_files
  | Configure of project_files
  | Agent of Domain.agent
  | Create of Action.new_card
  | Claim of Action.actor
  | Renew of Action.holder
  | Wait of Action.holder * string
  | Resume of Action.holder
  | Hand_back of Action.holder * string
  | Finish of Action.holder * string
  | Acquire of Action.acquisition
  | Evidence of Action.report
  | Coordinate of string * Role.command
  | Message of Action.message

let actor project card agent : Action.actor = { project; card; agent }

let holder project card agent attempt : Action.holder =
  { actor = actor project card agent; attempt }

let parse = function
  | [ "init" ] -> Init None
  | [ "init"; "--remote"; remote ] -> Init (Some remote)
  | [ "agent"; "guide"; project; agent ] -> Guide (project, agent)
  | [ "status" ] -> Status
  | [ "messages"; project ] -> Messages project
  | [ "restore"; project; card; destination ] -> Restore { project; card; destination }
  | [ "bundle"; project; destination ] -> Bundle { project; destination }
  | [ "project"; "register"; project; bundle_dir; map_file ] ->
      Register { project; bundle_dir; map_file }
  | [ "project"; "configure"; project; bundle_dir; map_file ] ->
      Configure { project; bundle_dir; map_file }
  | [ "agent"; "register"; project; id; name ] -> Agent { project; id; name }
  | "card" :: "create" :: project :: card :: title :: acceptance :: modules ->
      Create { project; card; title; acceptance; modules }
  | [ "claim"; p; c; a ] -> Claim (actor p c a)
  | [ "renew"; p; c; a; attempt ] -> Renew (holder p c a attempt)
  | [ "wait"; p; c; a; attempt; reason ] -> Wait (holder p c a attempt, reason)
  | [ "resume"; p; c; a; attempt ] -> Resume (holder p c a attempt)
  | [ "hand-back"; p; c; a; attempt; dir ] -> Hand_back (holder p c a attempt, dir)
  | [ "finish"; p; c; a; attempt; commit ] -> Finish (holder p c a attempt, commit)
  | [ "acquire"; p; c; a; attempt; kind; name ] ->
      Acquire { holder = holder p c a attempt; kind = Domain.resource_kind kind; name }
  | [ "evidence"; p; c; a; attempt; commit; check; outcome ] ->
      Evidence { holder = holder p c a attempt; commit; check; outcome = Domain.outcome outcome }
  | [ "say"; project; actor; target; text ] -> Message { project; actor; target; text }
  | _ -> Fault.invalid "Unknown command or arguments; run bb --help"

let actor_args (a : Action.actor) = [ a.project; a.card; a.agent ]
let holder_args (h : Action.holder) = actor_args h.actor @ [ h.attempt ]

let arguments = function
  | Init None -> [ "init" ]
  | Init (Some r) -> [ "init"; "--remote"; r ]
  | Guide (p, a) -> [ "agent"; "guide"; p; a ]
  | Status -> [ "status" ]
  | Messages p -> [ "messages"; p ]
  | Restore r -> [ "restore"; r.project; r.card; r.destination ]
  | Bundle r -> [ "bundle"; r.project; r.destination ]
  | Register r -> [ "project"; "register"; r.project; r.bundle_dir; r.map_file ]
  | Configure r -> [ "project"; "configure"; r.project; r.bundle_dir; r.map_file ]
  | Agent a -> [ "agent"; "register"; a.project; a.id; a.name ]
  | Create c -> [ "card"; "create"; c.project; c.card; c.title; c.acceptance ] @ c.modules
  | Claim a -> "claim" :: actor_args a
  | Renew h -> "renew" :: holder_args h
  | Wait (h, reason) -> ("wait" :: holder_args h) @ [ reason ]
  | Resume h -> "resume" :: holder_args h
  | Hand_back (h, dir) -> ("hand-back" :: holder_args h) @ [ dir ]
  | Finish (h, commit) -> ("finish" :: holder_args h) @ [ commit ]
  | Acquire r -> ("acquire" :: holder_args r.holder) @ [ Domain.resource_kind_name r.kind; r.name ]
  | Evidence r ->
      ("evidence" :: holder_args r.holder) @ [ r.commit; r.check; Domain.outcome_name r.outcome ]
  | Coordinate (project, command) -> Role.arguments project command
  | Message m -> [ "say"; m.project; m.actor; m.target; m.text ]
