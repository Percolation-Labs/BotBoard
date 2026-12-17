let call ?(operation=None) args = Client.run ~operation args
let exists path = try ignore (Unix.lstat path);true with Unix.Unix_error (Unix.ENOENT,_,_)->false
let write_new path content =
 let fd=Unix.openfile path [Unix.O_WRONLY;Unix.O_CREAT;Unix.O_EXCL] 0o600 in
 let ch=Unix.out_channel_of_descr fd in
 Fun.protect ~finally:(fun ()->close_out_noerr ch) (fun ()->output_string ch content)
let root () = Process.git ["rev-parse";"--show-toplevel"]
let default_id root =
 let name=Filename.basename root |> String.map (function
 | 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-' as c -> c | _ -> '-') in
 if name="" then "project" else String.sub name 0 (min 64 (String.length name))
let local root name = Filename.concat root (".botboard/"^name)
let project_id root = String.trim (Process.read (local root "project-id"))
let ensure_source () =
 match Process.run ["git";"rev-parse";"--verify";"HEAD^{commit}"] with
 | 0,_,_ -> false
 | _ ->
   ignore (Process.git ["symbolic-ref";"HEAD"]);
   let tree=Process.git ~input:"" ["mktree"] in
   let commit=Process.git ~input:"Initialize source identity for BotBoard\n"
    ["-c";"user.name=BotBoard";"-c";"user.email=botboard@localhost";"commit-tree";tree] in
   ignore (Process.git ["update-ref";"HEAD";commit;String.make (String.length commit) '0']);true
let write_scaffold root id =
 let dir=local root "" in
 if exists dir then Fault.conflict "Existing .botboard directory preserved; use project register/configure with explicit bundle and map paths";
 let guidance="Read .botboard/bundle/skills/WORK.md before working. Inspect the registered map and rules with bb board status and bb board open. Local edits to .botboard/project.json or bundle files take effect only after bb project configure. Work in the shared tree, program against small interfaces, and use explicit card and resource claims. Do not create agent worktrees or overwrite other workers' changes.\n" in
 let agent_path=Filename.concat root "AGENTS.md" in
 let add_agent=not (exists agent_path) in
 let files=["project-id",id^"\n";"README.md",guidance;"bundle/manifest.json",Starter_defaults.manifest;
  "bundle/settings.json",Starter_defaults.settings;"bundle/skills/WORK.md",Starter_defaults.work] in
 let tracked=Process.git_raw ["ls-tree";"-rz";"--name-only";"HEAD"] |> String.split_on_char '\000' |> List.filter ((<>) "") in
 let owned=List.sort_uniq String.compare ((if add_agent then ["AGENTS.md"] else []) @ tracked @ List.map (fun (p,_)->".botboard/"^p) files @ [".botboard/project.json"]) in
 let config=Json.obj ["modules",Json.obj ["project",Json.arr (List.map Json.str owned)];
  "finish_policy",Json.str "verified";"max_active_cards",`Int 20] in
 Unix.mkdir dir 0o700;Unix.mkdir (local root "bundle") 0o700;Unix.mkdir (local root "bundle/skills") 0o700;
 List.iter (fun (p,content)->write_new (local root p) content) (List.tl files);
 write_new (local root "project.json") (Yojson.Basic.pretty_to_string config^"\n");
 if add_agent then write_new agent_path guidance;
 write_new (local root "project-id") (id^"\n")
let setup operation requested remote =
 (match requested with Some id->Domain.id id;if id.[0]='-' then Fault.invalid "Unknown init option; see bb init --help" | None->());
 let initialized=call ("init"::remote) in
 let root=root () in
 let state=Json.field "state" (call ["status"]) in
 let projects=Json.list (Json.field "projects" state) in
 let marker=local root "project-id" in
 let id=match requested with Some id->id | None->
  if exists marker then project_id root else match projects with
  | [p]->Json.string (Json.field "id" p) | []->default_id root
  | _->Fault.conflict "Multiple projects exist; use bb project init <project> to select one" in
 let registered=List.exists (fun p->Json.string (Json.field "id" p)=id) projects in
 let source_initialized=if registered then false else (
  if exists (local root "") && not (exists marker) then Fault.conflict "Existing .botboard directory preserved; use explicit project register/configure paths";
  if exists marker && project_id root<>id then Fault.conflict "Local scaffold belongs to another project; use explicit project register paths";
  let created=ensure_source () in
  if not (exists marker) then write_scaffold root id;
  ignore (call ~operation ["project";"register";id;local root "bundle";local root "project.json"]);created) in
 let agents=Json.list (Json.field "agents" state) in
 if (not registered || exists marker) && not (List.exists (fun a->Json.string (Json.field "project" a)=id && Json.string (Json.field "id" a)="you") agents) then
  ignore (call ["agent";"register";id;"you";"You"]);
 Json.obj (Json.fields initialized @ ["project",Json.str id;"project_created",`Bool (not registered);
  "source_initialized",`Bool source_initialized;"next",Json.str (if exists marker then "bb board open; edit .botboard/project.json and run bb project configure to apply changes" else "bb board open; bb project --help")])
let run ~operation args =
 match args with
 | ["init";"--bare"] -> Some (call ["init"])
 | ["init";"--bare";"--remote";remote] | ["init";"--remote";remote;"--bare"] -> Some (call ["init";"--remote";remote])
 | ["init"] | ["project";"init"] -> Some (setup operation None [])
 | ["init";"--remote";remote] -> Some (setup operation None ["--remote";remote])
 | ["init";id;"--remote";remote] -> Some (setup operation (Some id) ["--remote";remote])
 | ["init";id] | ["project";"init";id] -> Some (setup operation (Some id) [])
 | ["project";"configure"] -> let root=root () in
   if not (exists (local root "project-id")) then Fault.invalid "No local scaffold; use bb project configure <project> <bundle-dir> <map.json>";
   Some (call ~operation ["project";"configure";project_id root;local root "bundle";local root "project.json"])
 | _ -> None
