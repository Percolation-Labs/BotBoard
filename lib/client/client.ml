open Domain

let receipt state operation request =
  match List.find_opt (fun (r : receipt) -> r.id = operation) state.receipts with
  | None -> None
  | Some r ->
      if r.request <> request then
        Fault.conflict "Operation ID already used for a different request";
      Some r.result

let require = function None -> Fault.invalid "No board; run bb init first" | Some x -> x

let tree_missing parent prefix expected =
  match parent with
  | None -> true
  | Some p -> (
      match Process.run [ "git"; "rev-parse"; "--verify"; p ^ ":" ^ prefix ] with
      | { status = Unix.WEXITED 0; stdout; _ } -> String.trim stdout <> expected
      | _ -> true)

let reconcile store tip operation request diagnostic =
  let fresh =
    try Store.read store
    with Fault.E fault ->
      let _, message = Fault.explain fault in
      Fault.io
        ("Publication outcome unknown: " ^ diagnostic ^ "; reconciliation failed: " ^ message
       ^ "; retry with --operation " ^ operation)
  in
  match fresh with
  | Some (accepted_tip, state) -> (
      match receipt state operation request with
      | Some result -> result
      | None when accepted_tip <> tip ->
          Fault.conflict ("Board moved; inspect and retry with --operation " ^ operation)
      | None ->
          Fault.io
            ("Board publication failed: " ^ diagnostic ^ "; retry with --operation " ^ operation))
  | None ->
      Fault.io
        ("Board unavailable after publication failed: " ^ diagnostic ^ "; retry with --operation "
       ^ operation)

let mutate store operation request action trees =
  let tip, state = require (Store.read store) in
  match receipt state operation request with
  | Some r -> r
  | None -> (
      let now = Clock.now () in
      let decision = Transition.apply ~operation ~now action state in
      (match action with
      | Action.Message message ->
          Plan_audit.preflight ~project:message.project ~parent:tip ~state message
      | _ -> ());
      Prepare.validate_workspace state action;
      let result = Json.obj [ ("operation_id", Json.str operation); ("result", decision.output) ] in
      let state =
        { decision.state with receipts = { id = operation; request; result } :: state.receipts }
      in
      State_validate.check state;
      let event =
        Json.obj
          [
            ("format", `Int 0);
            ("event_kind", Json.str (Action.event_kind action |> Action.event_name));
            ("operation_id", Json.str operation);
            ("expected_board", Json.str tip);
            ("observed_at", `Int now);
            ("request", Json.parse request);
          ]
      in
      let trees = List.filter (fun (prefix, oid) -> tree_missing (Some tip) prefix oid) trees in
      let candidate = Store.commit store ~parent:(Some tip) ~state ~event ~trees in
      match Store.publish store ~parent:(Some tip) ~candidate with
      | Ok Store.Accepted -> result
      | Ok Store.Verify ->
          reconcile store tip operation request
            "Remote push completed; read authority must confirm acceptance"
      | Error diagnostic -> reconcile store tip operation request diagnostic)

let confirm_init store diagnostic =
  match Store.read store with
  | Some _ -> ()
  | None ->
      Fault.io ("Initialization was not accepted: " ^ diagnostic ^ "; inspect authority and retry")

let init remote =
  let git_initialized = Store.ensure_repository ~create:(remote = None) in
  let store = Store.connect ?remote () in
  let result =
    match Store.read store with
    | Some (_, state) ->
        ignore state;
        Response.Initialized
          { authority = Store.authority store; initialized = false; git_initialized }
    | None ->
        let event = Json.obj [ ("kind", Json.str "initialized"); ("format", `Int 0) ] in
        let candidate = Store.commit store ~parent:None ~state:Domain.empty ~event ~trees:[] in
        (match Store.publish store ~parent:None ~candidate with
        | Ok Store.Accepted -> ()
        | Ok Store.Verify ->
            confirm_init store "Remote push completed but read authority has no board"
        | Error diagnostic -> confirm_init store diagnostic);
        Response.Initialized
          { authority = Store.authority store; initialized = true; git_initialized }
  in
  Store.configure remote;
  result

let snapshot () =
  let store = Store.connect () in
  let board_commit, state = require (Store.read store) in
  { Response.authority = Store.authority store; board_commit; state }

let restore (r : Request.restore) =
  let card = Transition.find_card (snapshot ()).state r.project r.card in
  (match card.checkpoint with
  | None -> Fault.invalid "Card has no checkpoint"
  | Some oid -> Capture.restore oid r.destination);
  Response.Restored r.destination

let instructions (r : Request.export) =
  let project =
    List.find_opt (fun (p : project) -> p.id = r.project) (snapshot ()).state.projects
  in
  (match project with
  | None -> Fault.invalid "Unknown project"
  | Some p ->
      let wrapper = Store.tree [ ("040000", p.bundle, "draft") ] in
      Capture.restore wrapper r.destination);
  Response.Instructions r.destination

let execute_request ~operation request =
  match request with
  | Request.Init remote -> init remote
  | Status -> Response.Snapshot (snapshot ())
  | Guide (project, agent) ->
      let view = snapshot () in
      Response.Guide
        (Agent_guide.describe ~authority:view.authority ~board_commit:view.board_commit
           ~now:(Clock.now ()) view.state ~project ~agent)
  | Messages project ->
      let state = (snapshot ()).state in
      if not (List.exists (fun (p : project) -> p.id = project) state.projects) then
        Fault.invalid "Unknown project";
      Response.Messages (List.filter (fun (m : message) -> m.project = project) state.messages)
  | Restore r -> restore r
  | Bundle r -> instructions r
  | request ->
      let operation = Option.value ~default:(Process.uid ()) operation in
      Domain.id operation;
      let store = Store.connect () in
      let prepared = Prepare.mutation store request in
      let identity =
        Json.encode
          (Json.obj
             [
               ("args", Json.arr (List.map Json.str (Request.arguments request)));
               ("attached", Json.arr prepared.attached);
             ])
      in
      mutate store operation identity prepared.action prepared.trees |> Response.accepted

let execute ~operation request =
  try execute_request ~operation request with
  | Sys_error message -> Fault.io message
  | Unix.Unix_error (error, operation, path) ->
      Fault.io (operation ^ " " ^ path ^ ": " ^ Unix.error_message error)

let run ~operation args = Request.parse args |> execute ~operation |> Response.json
