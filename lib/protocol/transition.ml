open Domain
open Action

type result = { state : Domain.t; output : Json.t }

let find description predicate xs =
  match List.find_opt predicate xs with
  | Some x -> x
  | None -> Fault.invalid ("Unknown " ^ description)

let project (s : Domain.t) p = find "project" (fun (x : project) -> x.id = p) s.projects

let registered (s : Domain.t) p a =
  find "agent" (fun (x : agent) -> x.project = p && x.id = a) s.agents

let agent s p a = ignore (registered s p a)
let find_card (s : Domain.t) p c = find "card" (fun (x : card) -> x.project = p && x.id = c) s.cards
let output state value = { state; output = value }

let save (s : Domain.t) (c : card) =
  let cards = c :: List.filter (fun (x : card) -> x.project <> c.project || x.id <> c.id) s.cards in
  output { s with cards } (Codec.card c)

let holder (c : card) actor attempt =
  match c.holding with
  | Some h when h.agent = actor && h.attempt = attempt -> h
  | _ -> Fault.conflict "Current holder and attempt required"

let remove_resources (s : Domain.t) p c =
  {
    s with
    resources = List.filter (fun (r : resource) -> r.project <> p || r.card <> c) s.resources;
  }

let nonempty s = if String.trim s = "" then Fault.invalid "Text must not be empty"

let extends_map old next =
  List.for_all
    (fun (name, paths) ->
      match List.assoc_opt name next with
      | Some files -> List.for_all (fun path -> List.mem path files) paths
      | None -> false)
    old

let project_action (s : Domain.t) (p : project) =
  (match List.find_opt (fun (old : project) -> old.id = p.id) s.projects with
  | Some old ->
      if old.source <> p.source then Fault.conflict "Project source identity cannot change";
      if
        (not (extends_map old.modules p.modules))
        && List.exists (fun (c : card) -> c.project = p.id && c.holding <> None) s.cards
      then Fault.conflict "Active attempts allow only additive project map changes"
  | None -> ());
  List.iter
    (fun (c : card) ->
      if c.project = p.id && List.exists (fun m -> not (List.mem_assoc m p.modules)) c.modules then
        Fault.conflict "Project update would orphan card modules")
    s.cards;
  output
    { s with projects = p :: List.filter (fun (x : project) -> x.id <> p.id) s.projects }
    (Codec.project p)

let create (s : Domain.t) p c title acceptance modules =
  id c;
  nonempty title;
  nonempty acceptance;
  let proj = project s p in
  if List.exists (fun (x : card) -> x.project = p && x.id = c) s.cards then
    Fault.conflict "Card already exists";
  if modules = [] || List.exists (fun m -> not (List.mem_assoc m proj.modules)) modules then
    Fault.invalid
      ("Card needs known modules; expected one or more of: "
      ^ String.concat ", " (List.map fst proj.modules));
  let active = List.filter (fun (x : card) -> x.project = p && x.status <> Done) s.cards in
  if List.length active >= proj.cap then Fault.conflict "Project active-card cap reached";
  save s
    {
      project = p;
      id = c;
      title;
      acceptance;
      modules;
      status = Open;
      holding = None;
      checkpoint = None;
      reason = "";
    }

let reclaim operation now (s : Domain.t) p c a =
  let card = find_card s p c and proj = project s p in
  let previous = Option.fold ~none:"" ~some:(fun (h : holding) -> h.attempt) card.holding in
  let holding = Lease.reclaim ~now ~operation ~agent:a ~model:(registered s p a).model proj card in
  save (remove_resources s p c)
    { card with status = Doing; holding = Some holding; reason = "took over " ^ previous }

let claim operation now (s : Domain.t) p c a =
  agent s p a;
  let card = find_card s p c and proj = project s p in
  if card.status = Done then Fault.conflict "Done cards cannot be claimed";
  match Commit_guard.live card with
  | Some h when h.agent = a && not (Lease.expired ~now h) -> output s (Codec.card card)
  | _ when card.status <> Open -> reclaim operation now s p c a
  | _ ->
      let lease = Some (Lease.grant ~now proj) in
      let holding =
        Some
          {
            model = (registered s p a).model;
            agent = a;
            attempt = operation;
            bundle = proj.bundle;
            policy = proj.policy;
            lease;
          }
      in
      save s { card with status = Doing; holding; reason = "" }

let finish (s : Domain.t) (card : card) (h : holding) commit =
  if card.status <> Doing then Fault.conflict "Finish requires doing state";
  let passed (e : evidence) =
    e.project = card.project && e.card = card.id && e.attempt = h.attempt && e.commit = commit
    && e.outcome = Passed
    && (h.policy <> Central || e.check = "central")
  in
  if h.policy <> Commit && not (List.exists passed s.evidence) then
    Fault.conflict "Matching passed evidence required by pinned finish policy";
  save
    (remove_resources s card.project card.id)
    { card with status = Done; holding = None; reason = "delivered " ^ commit }

let work now (s : Domain.t) p c actor attempt change =
  let card = find_card s p c in
  let h = holder card actor attempt in
  match change with
  | Wait value when card.status = Doing ->
      nonempty value;
      save s { card with status = Waiting; reason = value }
  | Resume when card.status = Waiting -> save s { card with status = Doing; reason = "" }
  | Renew -> save s { card with holding = Some (Lease.renew ~now h) }
  | Checkpoint value ->
      save (remove_resources s p c)
        {
          card with
          status = Open;
          holding = None;
          checkpoint = Some value;
          reason = "checkpoint captured";
        }
  | Finish commit -> finish s card h commit
  | _ -> Fault.conflict "Invalid card transition"

let resource_conflict (s : Domain.t) (r : resource) =
  let card = find_card s r.project r.card in
  let agent = Option.fold ~none:"unknown" ~some:(fun (h : holding) -> h.agent) card.holding in
  "Resource held by another attempt (agent " ^ agent ^ ", card " ^ r.card ^ ")"
  ^
  match r.kind with
  | Contract -> ""
  | File ->
      ". Shared-file contention: coordinate with the holder; if responsibilities are independent, \
       split " ^ r.name ^ " behind small interfaces before parallel edits."

let acquire (s : Domain.t) p c actor attempt kind name =
  let card = find_card s p c in
  ignore (holder card actor attempt);
  let proj = project s p in
  let allowed =
    match kind with
    | File ->
        path name;
        List.exists (fun m -> List.mem name (List.assoc m proj.modules)) card.modules
    | Contract -> List.mem name card.modules
  in
  if not allowed then Fault.conflict "Resource outside permitted surface";
  (match
     List.find_opt
       (fun (r : resource) ->
         r.project = p && r.kind = kind && r.name = name && r.attempt <> attempt)
       s.resources
   with
  | Some resource -> Fault.conflict (resource_conflict s resource)
  | None -> ());
  let resources =
    { project = p; card = c; attempt; kind; name }
    :: List.filter
         (fun (r : resource) -> not (r.project = p && r.kind = kind && r.name = name))
         s.resources
  in
  output { s with resources }
    (Json.obj [ ("resource", Json.str name); ("attempt", Json.str attempt) ])

let acquire_files (s : Domain.t) (h : Action.holder) names =
  let a = h.actor in
  ignore (holder (find_card s a.project a.card) a.agent h.attempt);
  let names = List.sort_uniq String.compare names in
  if names = [] then Fault.invalid "No files selected for acquisition";
  let state, conflicts =
    List.fold_left
      (fun (state, conflicts) name ->
        try
          let result = acquire state a.project a.card a.agent h.attempt File name in
          (result.state, conflicts)
        with Fault.E (Fault.Conflict reason) -> (state, (name ^ ": " ^ reason) :: conflicts))
      (s, []) names
  in
  if conflicts <> [] then Fault.conflict (String.concat "; " (List.rev conflicts));
  output state
    (Json.obj
       [ ("resources", Json.arr (List.map Json.str names)); ("attempt", Json.str h.attempt) ])

let evidence (s : Domain.t) p c actor attempt commit check outcome =
  ignore (holder (find_card s p c) actor attempt);
  nonempty check;

  let previous =
    List.filter
      (fun (e : evidence) ->
        not
          (e.project = p && e.card = c && e.attempt = attempt && e.commit = commit
         && e.check = check))
      s.evidence
  in
  let evidence = { project = p; card = c; attempt; commit; check; outcome } :: previous in
  output { s with evidence }
    (Json.obj
       [
         ("commit", Json.str commit);
         ("check", Json.str check);
         ("outcome", Json.str (outcome_name outcome));
       ])

let send_message operation (s : Domain.t) (m : Action.message) =
  agent s m.project m.actor;
  if m.target <> "all" then agent s m.project m.target;
  nonempty m.text;
  let message : Domain.message =
    { id = operation; project = m.project; actor = m.actor; target = m.target; text = m.text }
  in
  output { s with messages = s.messages @ [ message ] } (Codec.message message)

let register_agent (s : Domain.t) (a : agent) =
  ignore (project s a.project);
  id a.id;
  nonempty a.name;
  Option.iter model_name a.model;
  let model =
    match a.model with
    | Some _ -> a.model
    | None ->
        List.find_opt (fun (x : agent) -> x.project = a.project && x.id = a.id) s.agents
        |> Option.fold ~none:None ~some:(fun (x : agent) -> x.model)
  in
  let a = { a with model } in
  output
    {
      s with
      agents = a :: List.filter (fun (x : agent) -> x.project <> a.project || x.id <> a.id) s.agents;
    }
    (Json.obj [ ("agent", Json.str a.id) ])

let apply ~operation ~now action (s : Domain.t) =
  id operation;
  match action with
  | Project p ->
      if List.exists (fun (old : project) -> old.id = p.id) s.projects then
        Fault.conflict "Project already exists; use bb project configure to update it";
      project_action s p
  | Configure p ->
      ignore (project s p.id);
      project_action s p
  | Agent a -> register_agent s a
  | Create c -> create s c.project c.card c.title c.acceptance c.modules
  | Claim a -> claim operation now s a.project a.card a.agent
  | Reopen (actor, commit, reason) ->
      let state, result = Repair.reopen s actor ~commit ~reason in
      output state result
  | Correct_evidence (project, actor, receipt, outcome, reason) ->
      let state, result = Repair.correct s ~project ~actor ~receipt ~outcome ~reason in
      output state result
  | Work w ->
      let h = w.holder in
      let a = h.actor in
      work now s a.project a.card a.agent h.attempt w.change
  | Acquire r ->
      let h = r.holder in
      let a = h.actor in
      acquire s a.project a.card a.agent h.attempt r.kind r.name
  | Acquire_files (h, names) -> acquire_files s h names
  | Evidence r ->
      let h = r.holder in
      let a = h.actor in
      evidence s a.project a.card a.agent h.attempt r.commit r.check r.outcome
  | Coordinate (p, command) ->
      ignore (project s p);
      let state, result = Role.apply ~operation ~now s p command in
      output state result
  | Message m -> send_message operation s m
