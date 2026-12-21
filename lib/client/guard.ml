open Commit_guard

let notice =
  "Cooperative check: git commit --no-verify bypasses the hook and Git does not authenticate the \
   agent name."

let agent_identity = function
  | Some agent -> agent
  | None -> (
      match Staged.configured_agent () with
      | Some agent when agent <> "" -> agent
      | _ ->
          Fault.invalid "No agent: pass bb guard <project> <agent> or set git config botboard.agent"
      )

let explain project agent { path; status; reason } =
  let because =
    match reason with
    | Held _ -> "held"
    | Not_held { module_name; holder = Some other } ->
        "module " ^ module_name ^ ", held by agent " ^ other
    | Not_held { module_name; holder = None } ->
        "module " ^ module_name ^ ", not held by " ^ agent ^ "; run bb resource acquire " ^ project
        ^ " <card> " ^ agent ^ " <attempt> file " ^ path
    | Unmapped ->
        "not in any module of " ^ project
        ^ "; map it in .botboard/project.json and run bb project configure"
  in
  path ^ " (" ^ status ^ "): " ^ because

let row { path; status; reason } =
  let fields =
    match reason with
    | Held h ->
        [
          ("module", Json.str h.module_name);
          ("card", Json.str h.card);
          ("attempt", Json.str h.attempt);
        ]
    | Not_held _ | Unmapped -> []
  in
  Json.obj ([ ("path", Json.str path); ("status", Json.str status) ] @ fields)

let require_source (state : Domain.t) project =
  match List.find_opt (fun (p : Domain.project) -> p.id = project) state.projects with
  | None -> Fault.invalid "Unknown project"
  | Some p ->
      if Store.source_identity (Store.source_commit "HEAD") <> p.source then
        Fault.invalid ("This repository is not the registered source of project " ^ project)

let schematic () =
  let parse path raw =
    try Yojson.Safe.from_string raw
    with Yojson.Json_error message -> Fault.invalid (path ^ ": " ^ message)
  in
  match Staged.file ".botboard/studio.json" with
  | None -> ()
  | Some raw -> (
      let project =
        match Staged.file ".botboard/project.json" with
        | Some map -> parse ".botboard/project.json" map
        | None -> Fault.invalid ".botboard/studio.json requires .botboard/project.json in the index"
      in
      let topology = parse ".botboard/studio.json" raw in
      match Project_map.validate ~project ~topology with
      | Ok () -> ()
      | Error message -> Fault.invalid (".botboard/studio.json: Schematic rejected: " ^ message))

let check ?(separator = "; ") project agent =
  Domain.id project;
  let agent = agent_identity agent in
  Domain.id agent;
  let view = Client.snapshot () in
  let changes = List.map (fun (status, paths) -> { status; paths }) (Staged.changes ()) in
  require_source view.state project;
  schematic ();
  match decide view.state ~project ~agent changes with
  | Error refused ->
      Fault.conflict
        ("Commit guard refused "
        ^ string_of_int (List.length refused)
        ^ " staged path(s) for " ^ agent ^ ": "
        ^ String.concat separator (List.map (explain project agent) refused))
  | Ok checked ->
      Json.obj
        [
          ("authority", Json.str view.authority);
          ("board_commit", Json.str view.board_commit);
          ("project", Json.str project);
          ("agent", Json.str agent);
          ("checked", Json.arr (List.map row checked));
          ("notice", Json.str notice);
        ]

let run ?(multiline = false) args =
  let check = check ~separator:(if multiline then "\n" else "; ") in
  match args with
  | [ "guard"; project ] -> Some (check project None)
  | [ "guard"; project; agent ] -> Some (check project (Some agent))
  | _ -> None
