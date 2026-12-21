open Domain

let require condition reason = if not condition then Fault.conflict reason

let nonempty text =
  if String.trim text = "" then Fault.invalid "Correction reason must not be empty"

let registered (state : Domain.t) project actor =
  if not (List.exists (fun (a : agent) -> a.project = project && a.id = actor) state.agents) then
    Fault.invalid ("Unknown agent " ^ actor ^ " in project " ^ project)

let card (state : Domain.t) project id =
  match List.find_opt (fun (c : card) -> c.project = project && c.id = id) state.cards with
  | Some card -> card
  | None -> Fault.invalid ("Unknown card " ^ id ^ " in project " ^ project)

let save (state : Domain.t) (card : card) =
  {
    state with
    cards =
      card
      :: List.filter (fun (c : card) -> c.project <> card.project || c.id <> card.id) state.cards;
  }

let reopen_card state (card : card) actor reason =
  save state
    { card with status = Open; holding = None; reason = "reopened by " ^ actor ^ ": " ^ reason }

let reopen state (actor : Action.actor) ~commit ~reason =
  registered state actor.project actor.agent;
  nonempty reason;
  Domain.oid commit;
  let target = card state actor.project actor.card in
  require
    (target.status = Done && target.reason = "delivered " ^ commit)
    "Delivery changed: reopen requires a Done card at the expected commit";
  let state = reopen_card state target actor.agent reason in
  (state, Codec.card (card state actor.project actor.card))

let request (receipt : receipt) =
  let data = Json.parse receipt.request in
  (List.map Json.string (Json.list (Json.field "args" data)), Json.list (Json.field "attached" data))

let report (receipt : receipt) =
  match request receipt with
  | [ "evidence"; project; card; _; attempt; _; check; outcome ], `String commit :: _ ->
      Some { project; card; attempt; commit; check; outcome = Domain.outcome outcome }
  | _ -> None

let same (a : evidence) (b : evidence) =
  a.project = b.project && a.card = b.card && a.attempt = b.attempt && a.commit = b.commit
  && a.check = b.check

let target_report (state : Domain.t) project receipt =
  let target =
    match List.find_opt (fun (r : receipt) -> r.id = receipt) state.receipts with
    | Some target -> target
    | None -> Fault.invalid ("Unknown evidence operation " ^ receipt)
  in
  match report target with
  | Some evidence when evidence.project = project -> evidence
  | _ -> Fault.invalid "Target must be an evidence operation in this project"

let latest_report (state : Domain.t) target =
  List.find_opt
    (fun receipt ->
      match report receipt with Some evidence -> same evidence target | None -> false)
    state.receipts

let current_report (state : Domain.t) target receipt =
  require
    (Option.fold ~none:false
       ~some:(fun (r : receipt) -> r.id = receipt)
       (latest_report state target))
    "Evidence was superseded; name the latest evidence operation for this check";
  let current = List.find_opt (fun e -> same e target) state.evidence in
  require
    (target.outcome = Passed
    && Option.fold ~none:false ~some:(fun (e : evidence) -> e.outcome = Passed) current)
    "Correction requires a current Passed report; record a fresh check through its live holder"

let matching_finish (state : Domain.t) (target : evidence) =
  let latest =
    List.find_map
      (fun receipt ->
        match request receipt with
        | [ "finish"; project; card; _; attempt; _ ], `String commit :: _
          when project = target.project && card = target.card ->
            Some (attempt, commit)
        | _ -> None)
      state.receipts
  in
  latest = Some (target.attempt, target.commit)

let correct state ~project ~actor ~receipt ~outcome ~reason =
  registered state project actor;
  nonempty reason;
  if outcome = Passed then Fault.invalid "Correction outcome must be failed or skipped";
  let target = target_report state project receipt in
  current_report state target receipt;
  let target_card = card state project target.card in
  let reopened =
    target_card.status = Done
    && target_card.reason = "delivered " ^ target.commit
    && matching_finish state target
  in
  let state =
    {
      state with
      evidence = List.map (fun e -> if same e target then { e with outcome } else e) state.evidence;
    }
  in
  let state = if reopened then reopen_card state target_card actor reason else state in
  ( state,
    Json.obj
      [
        ("evidence_operation", Json.str receipt);
        ("card", Json.str target.card);
        ("commit", Json.str target.commit);
        ("check", Json.str target.check);
        ("outcome", Json.str (outcome_name outcome));
        ("reopened", `Bool reopened);
      ] )
