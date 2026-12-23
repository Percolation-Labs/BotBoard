open Domain

let require condition message = if not condition then Fault.invalid message
let nonempty value = require (String.trim value <> "") "Empty required text"

let unique label key rows =
  let seen = Hashtbl.create (List.length rows) in
  List.iter
    (fun row ->
      let id = key row in
      require (not (Hashtbl.mem seen id)) ("Duplicate " ^ label);
      Hashtbl.add seen id ())
    rows

let project state name =
  match List.find_opt (fun (p : project) -> p.id = name) state.projects with
  | Some p -> p
  | None -> Fault.invalid ("Unknown project reference: " ^ name)

let agent state p name =
  require
    (List.exists (fun (a : agent) -> a.project = p && a.id = name) state.agents)
    ("Unknown agent reference: " ^ name)

let card state p name =
  match List.find_opt (fun (c : card) -> c.project = p && c.id = name) state.cards with
  | Some c -> c
  | None -> Fault.invalid ("Unknown card reference: " ^ name)

let check_project (p : project) =
  id p.id;
  oid p.source;
  oid p.bundle;
  require (p.cap > 0) "Nonpositive active-card cap";
  Option.iter (fun n -> ignore (lease_seconds n)) p.lease;
  require (p.modules <> []) "Project needs modules";
  unique "module" fst p.modules;
  List.iter
    (fun (name, files) ->
      id name;
      List.iter path files)
    p.modules;
  unique "file ownership" Fun.id (List.concat_map snd p.modules)

let claim_receipt state project card attempt =
  let receipt =
    match List.find_opt (fun (r : receipt) -> r.id = attempt) state.receipts with
    | Some receipt -> receipt
    | None -> Fault.invalid "Attempt has no accepted claim receipt"
  in
  let args = Json.parse receipt.request |> Json.field "args" |> Json.list |> List.map Json.string in
  match args with
  | [ "claim"; p; c; agent ] when p = project && c = card ->
      let result = Json.field "result" receipt.result in
      let holding = Json.field "holding" result in
      require
        (Json.string (Json.field "attempt" holding) = attempt)
        "Claim receipt attempt mismatch";
      require (Json.string (Json.field "agent" holding) = agent) "Claim receipt actor mismatch";
      holding
  | _ -> Fault.invalid "Attempt receipt is not a claim for this card"

let check_card state (c : card) =
  id c.id;
  nonempty c.title;
  nonempty c.acceptance;
  let p = project state c.project in
  require
    (c.modules <> [] && List.for_all (fun m -> List.mem_assoc m p.modules) c.modules)
    "Card has unknown or empty module scope";
  Option.iter oid c.checkpoint;
  match (c.status, c.holding) with
  | (Open | Done), None -> ()
  | (Doing | Waiting), Some h ->
      agent state c.project h.agent;
      Option.iter model_name h.model;
      id h.attempt;
      oid h.bundle;
      let pinned = claim_receipt state c.project c.id h.attempt in
      require
        (Json.string (Json.field "agent" pinned) = h.agent)
        "Holder disagrees with claim receipt";
      require
        (Json.string (Json.field "bundle" pinned) = h.bundle)
        "Pinned bundle disagrees with claim receipt";
      require
        (Json.string (Json.field "policy" pinned) = policy_name h.policy)
        "Pinned policy disagrees with claim receipt";
      require
        (Option.map Json.string (Json.optional "model" pinned) = h.model)
        "Pinned model disagrees with claim receipt";
      Option.iter oid h.base_commit;
      require
        (Option.map Json.string (Json.optional "base_commit" pinned) = h.base_commit)
        "Pinned base_commit disagrees with claim receipt";
      let seconds = Option.map Json.integer (Json.optional "lease_seconds" pinned) in
      require
        (seconds = Option.map (fun (l : lease) -> l.seconds) h.lease)
        "Pinned lease disagrees with claim receipt"
  | _ -> Fault.invalid "Card state and holding disagree"

let check_resource state (r : resource) =
  let c = card state r.project r.card in
  let p = project state r.project in
  (match c.holding with
  | Some h when h.attempt = r.attempt -> ()
  | _ -> Fault.invalid "Resource does not belong to the current attempt");
  let permitted =
    match r.kind with
    | File ->
        path r.name;
        List.exists (fun m -> List.mem r.name (List.assoc m p.modules)) c.modules
    | Contract -> List.mem r.name c.modules
  in
  require permitted "Resource is outside card scope"

let check_evidence state (e : evidence) =
  ignore (card state e.project e.card);
  id e.attempt;
  ignore (claim_receipt state e.project e.card e.attempt);
  oid e.commit;
  nonempty e.check

let check_message state (m : message) =
  id m.id;
  ignore (project state m.project);
  agent state m.project m.actor;
  if m.target <> "all" then agent state m.project m.target;
  nonempty m.text

let check_receipt (r : receipt) =
  id r.id;
  let request = Json.parse r.request in
  let args = Json.list (Json.field "args" request) in
  require (args <> []) "Empty receipt request";
  List.iter (fun arg -> ignore (Json.string arg)) args;
  ignore (Json.list (Json.field "attached" request));
  require (Json.string (Json.field "operation_id" r.result) = r.id) "Receipt identity mismatch";
  ignore (Json.fields (Json.field "result" r.result))

let validate (state : t) =
  unique "project" (fun (p : project) -> p.id) state.projects;
  unique "agent" (fun (a : agent) -> (a.project, a.id)) state.agents;
  unique "card" (fun (c : card) -> (c.project, c.id)) state.cards;
  unique "held resource" (fun (r : resource) -> (r.project, r.kind, r.name)) state.resources;
  unique "evidence"
    (fun (e : evidence) -> (e.project, e.card, e.attempt, e.commit, e.check))
    state.evidence;
  unique "message" (fun (m : message) -> m.id) state.messages;
  unique "receipt" (fun (r : receipt) -> r.id) state.receipts;
  let holdings = List.filter_map (fun (c : card) -> c.holding) state.cards in
  unique "active attempt" (fun (h : holding) -> h.attempt) holdings;
  List.iter check_project state.projects;
  List.iter
    (fun (a : agent) ->
      id a.id;
      nonempty a.name;
      Option.iter model_name a.model;
      ignore (project state a.project))
    state.agents;
  List.iter (check_card state) state.cards;
  List.iter (check_resource state) state.resources;
  List.iter (check_evidence state) state.evidence;
  List.iter (check_message state) state.messages;
  List.iter check_receipt state.receipts

let check state =
  try validate state
  with Fault.E (Fault.Invalid message) -> Fault.invalid ("Invalid board: " ^ message)
