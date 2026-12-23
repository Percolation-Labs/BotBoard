open Domain

let s = Json.str
let o = Json.obj
let a f xs = Json.arr (List.map f xs)
let get k j = Json.string (Json.field k j)
let strings k j = List.map Json.string (Json.list (Json.field k j))
let nullable f = function None -> `Null | Some v -> f v
let option f = function `Null -> None | x -> Some (f x)

let project (p : project) =
  o
    ([
       ("id", s p.id);
       ("source", s p.source);
       ("bundle", s p.bundle);
       ("modules", o (List.map (fun (k, v) -> (k, a s v)) p.modules));
       ("finish_policy", s (policy_name p.policy));
       ("max_active_cards", `Int p.cap);
     ]
    @ match p.lease with None -> [] | Some n -> [ ("claim_lease_seconds", `Int n) ])

let model_fields model = Option.fold ~none:[] ~some:(fun v -> [ ("model", s v) ]) model

let base_commit_fields base = Option.fold ~none:[] ~some:(fun v -> [ ("base_commit", s v) ]) base

let holding (h : holding) =
  o
    ([
       ("agent", s h.agent);
       ("attempt", s h.attempt);
       ("bundle", s h.bundle);
       ("policy", s (policy_name h.policy));
     ]
    @ model_fields h.model
    @ base_commit_fields h.base_commit
    @
    match h.lease with
    | None -> []
    | Some l -> [ ("lease_seconds", `Int l.seconds); ("expires_at", `Int l.expires_at) ])

let card (c : card) =
  o
    [
      ("project", s c.project);
      ("id", s c.id);
      ("title", s c.title);
      ("acceptance", s c.acceptance);
      ("modules", a s c.modules);
      ("status", s (state_name c.status));
      ("holding", nullable holding c.holding);
      ("checkpoint", nullable s c.checkpoint);
      ("reason", s c.reason);
    ]

let agent (x : agent) =
  o ([ ("project", s x.project); ("id", s x.id); ("name", s x.name) ] @ model_fields x.model)

let resource (x : resource) =
  o
    [
      ("project", s x.project);
      ("card", s x.card);
      ("attempt", s x.attempt);
      ("kind", s (resource_kind_name x.kind));
      ("name", s x.name);
    ]

let evidence (x : evidence) =
  o
    [
      ("project", s x.project);
      ("card", s x.card);
      ("attempt", s x.attempt);
      ("commit", s x.commit);
      ("check", s x.check);
      ("outcome", s (outcome_name x.outcome));
    ]

let message (x : message) =
  o
    [
      ("id", s x.id);
      ("project", s x.project);
      ("actor", s x.actor);
      ("target", s x.target);
      ("text", s x.text);
    ]

let receipt (x : receipt) = o [ ("id", s x.id); ("request", s x.request); ("result", x.result) ]

let encode (x : t) =
  o
    [
      ("format", `Int 0);
      ("projects", a project x.projects);
      ("agents", a agent x.agents);
      ("cards", a card x.cards);
      ("resources", a resource x.resources);
      ("evidence", a evidence x.evidence);
      ("messages", a message x.messages);
      ("receipts", a receipt x.receipts);
    ]

let read_project j =
  let lease =
    match Json.optional "claim_lease_seconds" j with
    | None -> []
    | Some n -> [ ("claim_lease_seconds", n) ]
  in
  let settings =
    o
      ([
         ("modules", Json.field "modules" j);
         ("finish_policy", Json.field "finish_policy" j);
         ("max_active_cards", Json.field "max_active_cards" j);
       ]
      @ lease)
  in
  project_input (get "id" j) (get "source" j) (get "bundle" j) settings

let read_lease j =
  match (Json.optional "lease_seconds" j, Json.optional "expires_at" j) with
  | None, None -> None
  | Some seconds, Some expires_at ->
      Some { seconds = lease_seconds (Json.integer seconds); expires_at = Json.integer expires_at }
  | _ -> Fault.invalid "Attempt lease needs lease_seconds and expires_at"

let read_holding j =
  {
    model = Option.map Json.string (Json.optional "model" j);
    agent = get "agent" j;
    attempt = get "attempt" j;
    bundle = get "bundle" j;
    policy = policy (get "policy" j);
    lease = read_lease j;
    base_commit = Option.map Json.string (Json.optional "base_commit" j);
  }

let read_card j =
  {
    project = get "project" j;
    id = get "id" j;
    title = get "title" j;
    acceptance = get "acceptance" j;
    modules = strings "modules" j;
    status = card_state (get "status" j);
    holding = option read_holding (Json.field "holding" j);
    checkpoint = option Json.string (Json.field "checkpoint" j);
    reason = get "reason" j;
  }

let read_agent j : agent =
  {
    project = get "project" j;
    id = get "id" j;
    name = get "name" j;
    model = Option.map Json.string (Json.optional "model" j);
  }

let read_resource j : resource =
  {
    project = get "project" j;
    card = get "card" j;
    attempt = get "attempt" j;
    kind = resource_kind (get "kind" j);
    name = get "name" j;
  }

let read_evidence j : evidence =
  {
    project = get "project" j;
    card = get "card" j;
    attempt = get "attempt" j;
    commit = get "commit" j;
    check = get "check" j;
    outcome = outcome (get "outcome" j);
  }

let read_message j : message =
  {
    id = get "id" j;
    project = get "project" j;
    actor = get "actor" j;
    target = get "target" j;
    text = get "text" j;
  }

let read_receipt j : receipt =
  { id = get "id" j; request = get "request" j; result = Json.field "result" j }

let decode j =
  if Json.integer (Json.field "format" j) <> 0 then Fault.invalid "Unsupported board format";
  let rows f k = List.map f (Json.list (Json.field k j)) in
  let state =
    {
      projects = rows read_project "projects";
      agents = rows read_agent "agents";
      cards = rows read_card "cards";
      resources = rows read_resource "resources";
      evidence = rows read_evidence "evidence";
      messages = rows read_message "messages";
      receipts = rows read_receipt "receipts";
    }
  in
  State_validate.check state;
  state
