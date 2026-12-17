type policy = Commit | Verified | Central
type card_state = Open | Doing | Waiting | Done
type project = { id: string; source: string; bundle: string; modules: (string * string list) list; policy: policy; cap: int }
type agent = { project: string; id: string; name: string }
type holding = { agent: string; attempt: string; bundle: string; policy: policy }
type card = { project: string; id: string; title: string; acceptance: string; modules: string list; status: card_state; holding: holding option; checkpoint: string option; reason: string }
type resource = { project: string; card: string; attempt: string; kind: string; name: string }
type evidence = { project: string; card: string; attempt: string; commit: string; check: string; outcome: string }
type message = { id: string; project: string; actor: string; target: string; text: string }
type receipt = { id: string; request: string; result: Json.t }
type t = { projects: project list; agents: agent list; cards: card list; resources: resource list; evidence: evidence list; messages: message list; receipts: receipt list }
val empty : t
val id : string -> unit
val path : string -> unit
val policy_name : policy -> string
val policy : string -> policy
val project_input : string -> string -> string -> Json.t -> project
val state_name : card_state -> string
val card_state : string -> card_state
