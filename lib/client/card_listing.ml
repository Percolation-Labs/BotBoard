open Domain

type filters = { state : string; agent : string option; module_name : string option }

let usage =
  "Use bb card list PROJECT [--state open|doing|waiting|done|unfinished|all] [--agent ID] \
   [--module NAME]"

let parse args =
  let rec loop seen filters = function
    | [] -> filters
    | flag :: value :: rest when List.mem flag [ "--state"; "--agent"; "--module" ] ->
        if List.mem flag seen then Fault.invalid ("Repeated option " ^ flag ^ ". " ^ usage);
        let filters =
          match flag with
          | "--state" ->
              if not (List.mem value [ "open"; "doing"; "waiting"; "done"; "unfinished"; "all" ])
              then Fault.invalid ("Unknown card state " ^ value ^ ". " ^ usage);
              { filters with state = value }
          | "--agent" -> { filters with agent = Some value }
          | _ -> { filters with module_name = Some value }
        in
        loop (flag :: seen) filters rest
    | _ -> Fault.invalid usage
  in
  loop [] { state = "unfinished"; agent = None; module_name = None } args

let validate (state : Domain.t) project filters =
  let selected =
    match List.find_opt (fun (p : project) -> p.id = project) state.projects with
    | Some p -> p
    | None -> Fault.invalid ("Unknown project " ^ project)
  in
  Option.iter
    (fun name ->
      if not (List.exists (fun (a : agent) -> a.project = project && a.id = name) state.agents) then
        Fault.invalid ("Unknown agent " ^ name ^ " in project " ^ project))
    filters.agent;
  Option.iter
    (fun name ->
      if not (List.mem_assoc name selected.modules) then
        Fault.invalid ("Unknown module " ^ name ^ " in project " ^ project))
    filters.module_name

let matches project filters (card : card) =
  card.project = project
  && (match filters.state with
    | "all" -> true
    | "unfinished" -> card.status <> Done
    | name -> name = state_name card.status)
  && Option.fold ~none:true
       ~some:(fun agent ->
         match Commit_guard.live card with Some h -> h.agent = agent | None -> false)
       filters.agent
  && Option.fold ~none:true ~some:(fun name -> List.mem name card.modules) filters.module_name

let next now (card : card) =
  let argv =
    match Commit_guard.live card with
    | Some h ->
        let identity = [ card.project; card.id; h.agent; h.attempt ] in
        if Lease.expired ~now h then [ "bb"; "card"; "renew" ] @ identity
        else if card.status = Waiting then [ "bb"; "card"; "resume" ] @ identity
        else [ "bb"; "check"; "run" ] @ identity @ [ "<check>"; "--"; "<command>" ]
    | None when card.status = Open -> [ "bb"; "card"; "claim"; card.project; card.id; "<agent>" ]
    | None -> []
  in
  if argv = [] then `Null else Json.arr (List.map Json.str argv)

let list project filters =
  let snapshot = Client.snapshot () in
  validate snapshot.state project filters;
  let now = Clock.now () in
  let cards =
    snapshot.state.cards
    |> List.filter (matches project filters)
    |> List.sort (fun (a : card) (b : card) -> String.compare a.id b.id)
    |> List.map (fun card ->
        Json.obj [ ("card", Codec.card card); ("next_command", next now card) ])
  in
  Json.obj
    [
      ("authority", Json.str snapshot.authority);
      ("board_commit", Json.str snapshot.board_commit);
      ("project", Json.str project);
      ("cards", Json.arr cards);
    ]

let run = function
  | "card" :: "list" :: project :: args -> Some (list project (parse args))
  | [ "card"; "list" ] -> Fault.invalid usage
  | _ -> None
