type t = { action : Action.t; trees : (string * string) list; attached : Json.t list }

let source () = Store.source_commit "HEAD"

let bound_commit store project_id spec =
  let oid = Store.source_commit spec in
  let _, state =
    match Store.read store with
    | Some snapshot -> snapshot
    | None -> Fault.invalid "No board; run bb init first"
  in
  let project = List.find_opt (fun (p : Domain.project) -> p.id = project_id) state.projects in
  (match project with
  | None -> Fault.invalid "Unknown project"
  | Some p ->
      let roots = Store.source_identity oid in
      if roots <> p.source then
        Fault.conflict "Commit does not belong to the registered source history");
  oid

let schematic map_file settings =
  let path = Filename.concat (Filename.dirname map_file) "studio.json" in
  if Sys.file_exists path then
    let project = Yojson.Safe.from_string (Json.encode settings) in
    let topology =
      try Yojson.Safe.from_string (Process.read path)
      with Yojson.Json_error message -> Fault.invalid (path ^ ": " ^ message)
    in
    match Project_map.validate ~project ~topology with
    | Ok () -> ()
    | Error message -> Fault.invalid (path ^ ": Schematic rejected: " ^ message)

let file_exists path =
  try
    ignore (Unix.lstat path);
    true
  with Unix.Unix_error (Unix.ENOENT, _, _) -> false

let repo_root () =
  let path = Process.git_raw [ "rev-parse"; "--show-toplevel" ] in
  if String.ends_with ~suffix:"\n" path then String.sub path 0 (String.length path - 1) else path

let purged_paths store (project : Domain.project) =
  let state =
    match Store.read store with
    | Some (_, state) -> state
    | None -> Fault.invalid "No board; run bb init first"
  in
  let existing =
    match List.find_opt (fun (p : Domain.project) -> p.id = project.id) state.projects with
    | Some p -> p
    | None -> Fault.invalid ("Unknown project: " ^ project.id)
  in
  let next_paths = List.concat_map snd project.modules in
  let removed =
    List.concat_map snd existing.modules
    |> List.filter (fun path -> not (List.mem path next_paths))
    |> List.sort_uniq String.compare
  in
  let root = repo_root () in
  List.iter
    (fun path ->
      if file_exists (Filename.concat root path) then
        Fault.conflict ("Cannot purge existing file: " ^ path ^ "; delete it first"))
    removed;
  removed

let project_with_bundle ?(purge = false) store configure (r : Request.project_files) tree =
  let settings = Json.parse (Process.read r.map_file) in
  schematic r.map_file settings;
  let commit = source () in
  let root = Store.source_identity commit in
  let project = Domain.project_input r.project root tree settings in
  let tracked =
    Process.git_raw [ "ls-tree"; "--full-tree"; "-rz"; "--name-only"; commit ]
    |> String.split_on_char '\000'
  in
  let owned = List.concat_map snd project.modules in
  List.iter
    (fun path ->
      if path <> "" && not (List.mem path owned) then
        Fault.invalid ("Unmapped tracked file: " ^ path))
    tracked;
  let action, attached =
    if purge then
      let purged = purged_paths store project in
      ( Action.Configure_purge (project, purged),
        [ Json.str tree; Codec.project project; Json.arr (List.map Json.str purged) ] )
    else
      ( (if configure then Action.Configure project else Action.Project project),
        [ Json.str tree; Codec.project project ] )
  in
  { action; trees = [ ("bundles/" ^ tree, tree) ]; attached }

let project ?(purge = false) store configure (r : Request.project_files) =
  project_with_bundle ~purge store configure r (Capture.bundle r.bundle_dir)

let project_map ?(purge = false) store (r : Request.project_map) =
  let state =
    match Store.read store with
    | Some (_, state) -> state
    | None -> Fault.invalid "No board; run bb init first"
  in
  let existing =
    match List.find_opt (fun (p : Domain.project) -> p.id = r.project) state.projects with
    | Some project -> project
    | None -> Fault.invalid ("Unknown project: " ^ r.project)
  in
  project_with_bundle ~purge store true
    { project = r.project; bundle_dir = ""; map_file = r.map_file }
    existing.bundle

let plain action = { action; trees = []; attached = [] }
let work holder change = plain (Action.Work { holder; change })

let checkpoint store (holder : Action.holder) directory =
  let base = bound_commit store holder.actor.project "HEAD" in
  let tree = Capture.checkpoint ~base directory in
  {
    action = Action.Work { holder; change = Action.Checkpoint tree };
    trees = [ ("checkpoints/" ^ tree, tree) ];
    attached = [ Json.str tree ];
  }

let module_files store project name =
  let state =
    match Store.read store with
    | Some (_, state) -> state
    | None -> Fault.invalid "No board; run bb init first"
  in
  match List.find_opt (fun (p : Domain.project) -> p.id = project) state.projects with
  | None -> Fault.invalid "Unknown project"
  | Some p -> (
      match List.assoc_opt name p.modules with
      | Some files -> files
      | None -> Fault.invalid ("Unknown module " ^ name))

let acquire_files store (holder : Action.holder) selection =
  let names =
    match selection with
    | Request.Named names -> names
    | Staged ->
        ignore (bound_commit store holder.actor.project "HEAD");
        Staged.changes () |> List.concat_map snd
    | Module name -> module_files store holder.actor.project name
  in
  let names = List.sort_uniq String.compare names in
  if names = [] then Fault.invalid "No files selected for acquisition";
  {
    (plain (Action.Acquire_files (holder, names))) with
    attached = [ Json.arr (List.map Json.str names) ];
  }

let completion_paths (state : Domain.t) (holder : Action.holder) =
  let project = holder.actor.project in
  let card = Transition.find_card state project holder.actor.card in
  let map = List.find (fun (p : Domain.project) -> p.id = project) state.projects in
  let held_elsewhere path =
    List.exists
      (fun (r : Domain.resource) ->
        r.project = project && r.card <> card.id && r.kind = Domain.File && r.name = path
        && Option.fold ~none:false
             ~some:(fun (h : Domain.holding) -> h.attempt = r.attempt)
             (Commit_guard.live (Transition.find_card state project r.card)))
      state.resources
  in
  List.concat_map (fun name -> List.assoc name map.modules) card.modules
  |> List.sort_uniq String.compare
  |> List.filter (fun path -> not (held_elsewhere path))

let completion_read args =
  Process.git_raw
    ~env:[ ("GIT_OPTIONAL_LOCKS", "0") ]
    ([ "-c"; "diff.autoRefreshIndex=false" ] @ args)
  |> String.split_on_char '\000'
  |> List.filter (( <> ) "")

let completion_diff commit flags =
  (* Numstat compares content even with a stale stat cache; name-only can
     report unchanged files when automatic index refresh is disabled. *)
  completion_read
    ([
       "diff"; "--numstat"; "--no-relative"; "--no-ext-diff"; "--no-textconv"; "--no-renames"; "-z";
     ]
    @ flags @ [ commit; "--" ])
  |> List.map (fun row ->
      let first = String.index row '\t' in
      let second = String.index_from row (first + 1) '\t' in
      String.sub row (second + 1) (String.length row - second - 1))

let validate_workspace state = function
  | Action.Work { holder; change = Action.Finish commit } ->
      let paths = completion_paths state holder in
      if paths <> [] then
        let untracked =
          completion_read
            ([ "ls-files"; "--others"; "--full-name"; "-z"; "--" ]
            @ List.map (fun path -> ":(top,literal)" ^ path) paths)
        in
        let changed =
          completion_diff commit [] @ completion_diff commit [ "--cached" ] @ untracked
          |> List.filter (fun path -> List.mem path paths)
          |> List.sort_uniq String.compare
        in
        if changed <> [] then
          Fault.conflict
            ("Commit first: card files differ from delivery commit: "
            ^ String.concat ", " (List.map (Printf.sprintf "%S") changed)
            ^ "; commit intended changes and supply that commit")
  | _ -> ()

let mutation store = function
  | Request.Register r -> project store false r
  | Configure r -> project store true r
  | Configure_purge r -> project ~purge:true store true r
  | Configure_map r -> project_map store r
  | Configure_map_purge r -> project_map ~purge:true store r
  | Agent a -> plain (Action.Agent a)
  | Create c -> plain (Action.Create c)
  | Claim a ->
      let base = try Some (bound_commit store a.project "HEAD") with Fault.E _ -> None in
      plain (Action.Claim (a, base))
  | Renew h -> work h Action.Renew
  | Wait (h, reason) -> work h (Action.Wait reason)
  | Resume h -> work h Action.Resume
  | Hand_back (h, dir) -> checkpoint store h dir
  | Finish (h, spec) ->
      let commit = bound_commit store h.actor.project spec in
      { (work h (Action.Finish commit)) with attached = [ Json.str commit ] }
  | Acquire r -> plain (Action.Acquire r)
  | Acquire_files (holder, selection) -> acquire_files store holder selection
  | Evidence r ->
      let commit = bound_commit store r.holder.actor.project r.commit in
      { (plain (Action.Evidence { r with commit })) with attached = [ Json.str commit ] }
  | Reopen (actor, spec, reason) ->
      let commit = bound_commit store actor.project spec in
      { (plain (Action.Reopen (actor, commit, reason))) with attached = [ Json.str commit ] }
  | Correct_evidence (project, actor, receipt, outcome, reason) ->
      plain (Action.Correct_evidence (project, actor, receipt, outcome, reason))
  | Coordinate (project, command) -> plain (Action.Coordinate (project, command))
  | Message m -> plain (Action.Message m)
  | Init _ | Status | Guide _ | Messages _ | Restore _ | Bundle _ ->
      Fault.invalid "Expected a mutation"
