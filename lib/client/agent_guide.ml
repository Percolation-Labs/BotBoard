open Domain

let strings xs = Json.arr (List.map Json.str xs)
let command args = strings args

let rules bundle =
  Json.obj
    [
      ("bundle", Json.str bundle);
      ("agreement", Agreement.describe bundle);
      ("read_manifest", command [ "git"; "show"; bundle ^ ":manifest.json" ]);
      ("list_files", command [ "git"; "ls-tree"; "-r"; "--name-only"; bundle ]);
    ]

let lease now identity (h : holding) =
  match h.lease with
  | None -> `Null
  | Some l ->
      Json.obj
        [
          ("expires_at", `Int l.expires_at);
          ("observed_at", `Int now);
          ("expired", `Bool (Lease.expired ~now h));
          ("idle_seconds", `Int (now - (l.expires_at - l.seconds)));
          ("renew_command", command ([ "bb"; "card"; "renew" ] @ identity));
        ]

let work now (project : project) (card : card) (holder : holding) =
  let paths = List.concat_map (fun name -> List.assoc name project.modules) card.modules in
  let identity = [ project.id; card.id; holder.agent; holder.attempt ] in
  let next =
    match card.status with
    | _ when Lease.expired ~now holder -> [ "bb"; "card"; "renew" ] @ identity
    | Waiting -> [ "bb"; "card"; "resume" ] @ identity
    | _ -> [ "bb"; "check"; "record" ] @ identity @ [ "<commit>"; "<check>"; "<outcome>" ]
  in
  Json.obj
    [
      ("card", Codec.card card);
      ("permitted_files", strings paths);
      ("instructions", rules holder.bundle);
      ("finish_policy", Json.str (policy_name holder.policy));
      ("lease", lease now identity holder);
      ("next_command", command next);
    ]

let assigned project agent (card : card) =
  if card.project <> project then None
  else match card.holding with Some h when h.agent = agent -> Some (card, h) | _ -> None

let context (state : t) project assignments =
  let owns card attempt =
    List.exists (fun ((c : card), (h : holding)) -> c.id = card && h.attempt = attempt) assignments
  in
  let resources =
    List.filter (fun (r : resource) -> r.project = project && owns r.card r.attempt) state.resources
  in
  let evidence =
    List.filter (fun (e : evidence) -> e.project = project && owns e.card e.attempt) state.evidence
  in
  let encoded = Codec.encode { empty with resources; evidence } in
  [ ("resources", Json.field "resources" encoded); ("evidence", Json.field "evidence" encoded) ]

let model_declaration (state : t) project agent =
  let a = List.find (fun (a : agent) -> a.project = project && a.id = agent) state.agents in
  [
    ("model", Option.fold ~none:`Null ~some:Json.str a.model);
    ( "model_notice",
      Json.str
        (match a.model with
        | Some _ ->
            "Self-reported model. Attempts pin this label; hand back and reclaim if the model \
             changes."
        | None ->
            "Declare your model/version before claiming work; use unknown if unavailable, human \
             for a person.") );
    ( "model_command",
      command [ "bb"; "agent"; "register"; project; agent; a.name; "--model"; "<model/version>" ] );
  ]

let active_peers (state : t) project agent =
  let held_files card attempt =
    List.filter_map
      (fun (r : resource) ->
        if r.project = project && r.kind = File && r.card = card && r.attempt = attempt then
          Some r.name
        else None)
      state.resources
  in
  state.cards
  |> List.filter_map (fun (c : card) ->
      if c.project <> project then None
      else
        match Commit_guard.live c with
        | Some h when h.agent <> agent ->
            Some
              (Json.obj
                 [
                   ("card", Json.str c.id);
                   ("agent", Json.str h.agent);
                   ("attempt", Json.str h.attempt);
                   ("status", Json.str (state_name c.status));
                   ("modules", strings c.modules);
                   ("base_commit", Option.fold ~none:`Null ~some:Json.str h.base_commit);
                   ("files", strings (held_files c.id h.attempt));
                 ])
        | _ -> None)

let recent_ci_breaks (state : t) project =
  state.messages
  |> List.filter_map (fun (m : message) ->
      if m.project <> project || not (Ci_break.is_ci_break m.text) then None
      else
        try Some (Ci_break.json ~operation:m.id ~actor:m.actor (Ci_break.parse m.text))
        with Fault.E _ -> None)
  |> List.rev
  |> List.filteri (fun i _ -> i < 10)
  |> List.rev

let describe ~authority ~board_commit ~now (state : t) ~project ~agent =
  let selected =
    match List.find_opt (fun (p : project) -> p.id = project) state.projects with
    | Some p -> p
    | None -> Fault.invalid "Unknown project"
  in
  if not (List.exists (fun (a : agent) -> a.project = project && a.id = agent) state.agents) then
    Fault.invalid "Unknown agent";
  let assignments = List.filter_map (assigned project agent) state.cards in
  let messages =
    List.filter
      (fun (m : message) ->
        m.project = project && (m.target = agent || m.target = "all" || m.actor = agent))
      state.messages
  in
  let recent = List.rev messages |> List.filteri (fun i _ -> i < 20) |> List.rev in
  Json.obj
    ([
       ("authority", Json.str authority);
       ("board_commit", Json.str board_commit);
       ("project", Json.str project);
       ("agent", Json.str agent);
       ("project_instructions", rules selected.bundle);
       ("work", Json.arr (List.map (fun (c, h) -> work now selected c h) assignments));
       ("active_peers", Json.arr (active_peers state project agent));
       ("recent_ci_breaks", Json.arr (recent_ci_breaks state project));
       ("messages", Json.arr (List.map Codec.message recent));
       ("message_count", `Int (List.length messages));
       ("message_history", command [ "bb"; "message"; "list"; project ]);
       ( "notice",
         Json.str
           "Read the pinned manifest and its policy entrypoints. Commands are suggestions; replace \
            placeholders after inspecting current state. Messages are history, not an unread or \
            approved queue. Checks must actually run against the named commit before recording \
            results." );
     ]
    @ model_declaration state project agent
    @ context state project assignments)
