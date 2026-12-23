let call ?(operation = None) args = Client.execute ~operation args |> Response.json

let exists path =
  try
    ignore (Unix.lstat path);
    true
  with Unix.Unix_error (Unix.ENOENT, _, _) -> false

let write_new path content =
  let fd = Unix.openfile path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL ] 0o600 in
  let ch = Unix.out_channel_of_descr fd in
  Fun.protect ~finally:(fun () -> close_out_noerr ch) (fun () -> output_string ch content)

let root () =
  let path = Process.git_raw [ "rev-parse"; "--show-toplevel" ] in
  if String.ends_with ~suffix:"\n" path then String.sub path 0 (String.length path - 1) else path

let ensure_local_excludes () =
  try
    let exclude = Process.git [ "rev-parse"; "--git-path"; "info/exclude" ] in
    let info_dir = Filename.dirname exclude in
    if not (exists info_dir) then Unix.mkdir info_dir 0o755;
    let existing = if exists exclude then Process.read exclude else "" in
    let lines = String.split_on_char '\n' existing |> List.map String.trim in
    let missing =
      List.filter (fun entry -> not (List.mem entry lines)) [ "/.studio-log"; "/.studio-token" ]
    in
    if missing <> [] then
      let prefix = if existing = "" || String.ends_with ~suffix:"\n" existing then "" else "\n" in
      let ch = open_out_gen [ Open_wronly; Open_creat; Open_append; Open_binary ] 0o644 exclude in
      Fun.protect
        ~finally:(fun () -> close_out_noerr ch)
        (fun () -> output_string ch (prefix ^ String.concat "\n" missing ^ "\n"))
  with _ -> ()

let default_id root =
  let name =
    Filename.basename root
    |> String.map (function
      | ('a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '-') as c -> c
      | _ -> '-')
  in
  if name = "" then "project" else String.sub name 0 (min 64 (String.length name))

let local root name = Filename.concat root (".botboard/" ^ name)
let project_id root = String.trim (Process.read (local root "project-id"))

let ensure_source () =
  match Process.run [ "git"; "rev-parse"; "--verify"; "HEAD^{commit}" ] with
  | { status = Unix.WEXITED 0; _ } -> false
  | _ ->
      ignore (Process.git [ "symbolic-ref"; "HEAD" ]);
      let tree = Process.git ~input:"" [ "mktree" ] in
      let commit =
        Process.git ~input:"Initialize source identity for BotBoard\n"
          [ "-c"; "user.name=BotBoard"; "-c"; "user.email=botboard@localhost"; "commit-tree"; tree ]
      in
      ignore (Process.git [ "update-ref"; "HEAD"; commit; String.make (String.length commit) '0' ]);
      true

let scaffold_files id =
  ( Starter_defaults.start,
    [
      ("project-id", id ^ "\n");
      ("README.md", Starter_defaults.start);
      ("bundle/manifest.json", Starter_defaults.manifest);
      ("bundle/agreement.md", Starter_defaults.agreement);
      ("bundle/settings.json", Starter_defaults.settings);
      ("bundle/skills/work.md", Starter_defaults.work);
      ("bundle/language-policy.md", Starter_defaults.language_policy);
      ("bundle/python-policy.md", Starter_defaults.python_policy);
      ("bundle/ocaml-policy.md", Starter_defaults.ocaml_policy);
      ("bundle/typescript-policy.md", Starter_defaults.typescript_policy);
      ("bundle/interface-workflow.md", Starter_defaults.interface_workflow);
      ("bundle/surface-policy.md", Starter_defaults.surface_policy);
      ("bundle/test-policy.md", Starter_defaults.test_policy);
      ("bundle/delivery-policy.md", Starter_defaults.delivery_policy);
    ] )

let scaffold_config files add_agent =
  let tracked =
    Process.git_raw [ "ls-tree"; "--full-tree"; "-rz"; "--name-only"; "HEAD" ]
    |> String.split_on_char '\000'
    |> List.filter (( <> ) "")
  in
  let generated = List.map (fun (path, _) -> ".botboard/" ^ path) files in
  let owned =
    List.sort_uniq String.compare
      ((if add_agent then [ "AGENTS.md" ] else [])
      @ tracked @ generated @ [ ".botboard/project.json" ])
  in
  List.iter Domain.path owned;
  Json.obj
    [
      ("modules", Json.obj [ ("project", Json.arr (List.map Json.str owned)) ]);
      ("finish_policy", Json.str "verified");
      ("max_active_cards", `Int 20);
      ("claim_lease_seconds", `Int Domain.default_lease_seconds);
    ]

let write_scaffold root id =
  let dir = local root "" in
  if exists dir then
    Fault.conflict "Existing .botboard directory preserved; use explicit project paths";
  let guidance, files = scaffold_files id in
  let agent_path = Filename.concat root "AGENTS.md" in
  let add_agent = not (exists agent_path) in
  let config = scaffold_config files add_agent in
  Unix.mkdir dir 0o700;
  Unix.mkdir (local root "bundle") 0o700;
  Unix.mkdir (local root "bundle/skills") 0o700;
  List.iter (fun (path, content) -> write_new (local root path) content) (List.tl files);
  write_new (local root "project.json") (Yojson.Basic.pretty_to_string config ^ "\n");
  if add_agent then write_new agent_path guidance;
  write_new (local root "project-id") (id ^ "\n")

let selected_id root (projects : Domain.project list) = function
  | Some id -> id
  | None when exists (local root "project-id") -> project_id root
  | None -> (
      match projects with
      | [ p ] -> p.Domain.id
      | [] -> default_id root
      | _ -> Fault.conflict "Multiple projects exist; use bb project init <project> to select one")

let local_project root id : Request.project_files =
  { project = id; bundle_dir = local root "bundle"; map_file = local root "project.json" }

let register_project operation root id =
  let marker = local root "project-id" in
  if exists (local root "") && not (exists marker) then
    Fault.conflict
      "Existing .botboard directory preserved; use explicit project register/configure paths";
  if exists marker && project_id root <> id then
    Fault.conflict "Local scaffold belongs to another project; use explicit project register paths";
  let created = ensure_source () in
  ignore (Store.source_identity (Store.source_commit "HEAD"));
  if not (exists marker) then write_scaffold root id;
  ignore (call ~operation (Request.Register (local_project root id)));
  created

let next_steps ~fresh ~scaffold id =
  if fresh then
    List.hd (String.split_on_char '\n' Starter_defaults.start)
    ^ "\n  Read .botboard/README.md and run bb agent guide " ^ id ^ " you"
  else if scaffold then
    "bb board open; edit .botboard/project.json and run bb project configure to apply changes"
  else "bb board open; bb project --help"

let setup operation requested remote =
  (match requested with
  | Some id ->
      Domain.id id;
      if id.[0] = '-' then Fault.invalid "Unknown init option; see bb init --help"
  | None -> ());
  let initialized = call (Request.Init remote) in
  ensure_local_excludes ();
  let root = root () in
  let state = (Client.snapshot ()).state in
  let projects = state.projects in
  let marker = local root "project-id" in
  let id = selected_id root projects requested in
  let registered = List.exists (fun (p : Domain.project) -> p.id = id) projects in
  let fresh = (not registered) && not (exists (local root "")) in
  let source_initialized = if registered then false else register_project operation root id in
  let agents = state.agents in
  if
    ((not registered) || exists marker)
    && not (List.exists (fun (a : Domain.agent) -> a.project = id && a.id = "you") agents)
  then ignore (call (Request.Agent { project = id; id = "you"; name = "You"; model = None }));
  Json.obj
    (Json.fields initialized
    @ [
        ("project", Json.str id);
        ("project_created", `Bool (not registered));
        ("source_initialized", `Bool source_initialized);
        ("next", Json.str (next_steps ~fresh ~scaffold:(exists marker) id));
      ])

let run ~operation args =
  match args with
  | [ "init"; "--bare" ] -> Some (call (Request.Init None))
  | [ "init"; "--bare"; "--remote"; remote ] | [ "init"; "--remote"; remote; "--bare" ] ->
      Some (call (Request.Init (Some remote)))
  | [ "init" ] | [ "project"; "init" ] -> Some (setup operation None None)
  | [ "init"; "--remote"; remote ] -> Some (setup operation None (Some remote))
  | [ "init"; id; "--remote"; remote ] -> Some (setup operation (Some id) (Some remote))
  | [ "init"; id ] | [ "project"; "init"; id ] -> Some (setup operation (Some id) None)
  | [ "project"; "configure" ] ->
      let root = root () in
      if not (exists (local root "project-id")) then
        Fault.invalid
          "No local scaffold; use bb project configure <project> <bundle-dir> <map.json>";
      Some (call ~operation (Request.Configure (local_project root (project_id root))))
  | [ "project"; "configure"; "--purge" ] ->
      let root = root () in
      if not (exists (local root "project-id")) then
        Fault.invalid
          "No local scaffold; use bb project configure <project> <bundle-dir> <map.json> --purge";
      Some (call ~operation (Request.Configure_purge (local_project root (project_id root))))
  | [ "project"; "configure"; project; "--map"; map_file ] ->
      Some (call ~operation (Request.Configure_map { project; map_file }))
  | [ "project"; "configure"; project; "--map"; map_file; "--purge" ]
  | [ "project"; "configure"; "--purge"; project; "--map"; map_file ] ->
      Some (call ~operation (Request.Configure_map_purge { project; map_file }))
  | _ -> None
