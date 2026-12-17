type t = { action : Action.t; trees : (string * string) list; attached : Json.t list }

let source () = Store.source_commit "HEAD"

let bound_commit project_id spec =
  let oid = Store.source_commit spec in
  let _, state =
    match Store.read (Store.connect ()) with
    | Some snapshot -> snapshot
    | None -> Fault.invalid "No board; run bb init first"
  in
  let project = List.find_opt (fun (p : Domain.project) -> p.id = project_id) state.projects in
  (match project with
  | None -> Fault.invalid "Unknown project"
  | Some p ->
      let roots = Process.git [ "rev-list"; "--max-parents=0"; oid ] in
      if roots <> p.source then
        Fault.conflict "Commit does not belong to the registered source history");
  oid

let project configure (r : Request.project_files) =
  let tree = Capture.bundle r.bundle_dir in
  let settings = Json.parse (Process.read r.map_file) in
  let commit = source () in
  let root = Process.git [ "rev-list"; "--max-parents=0"; commit ] in
  let project = Domain.project_input r.project root tree settings in
  let tracked =
    Process.git_raw [ "ls-tree"; "-rz"; "--name-only"; commit ] |> String.split_on_char '\000'
  in
  let owned = List.concat_map snd project.modules in
  List.iter
    (fun path ->
      if path <> "" && not (List.mem path owned) then
        Fault.invalid ("Unmapped tracked file: " ^ path))
    tracked;
  {
    action = (if configure then Action.Configure project else Action.Project project);
    trees = [ ("bundles/" ^ tree, tree) ];
    attached = [ Json.str tree; Codec.project project ];
  }

let plain action = { action; trees = []; attached = [] }
let work holder change = plain (Action.Work { holder; change })

let checkpoint (holder : Action.holder) directory =
  ignore (bound_commit holder.actor.project "HEAD");
  let tree = Capture.checkpoint directory in
  {
    action = Action.Work { holder; change = Action.Checkpoint tree };
    trees = [ ("checkpoints/" ^ tree, tree) ];
    attached = [ Json.str tree ];
  }

let mutation = function
  | Request.Register r -> project false r
  | Configure r -> project true r
  | Agent a -> plain (Action.Agent a)
  | Create c -> plain (Action.Create c)
  | Claim a -> plain (Action.Claim a)
  | Wait (h, reason) -> work h (Action.Wait reason)
  | Resume h -> work h Action.Resume
  | Hand_back (h, dir) -> checkpoint h dir
  | Finish (h, spec) ->
      let commit = bound_commit h.actor.project spec in
      { (work h (Action.Finish commit)) with attached = [ Json.str commit ] }
  | Acquire r -> plain (Action.Acquire r)
  | Evidence r ->
      let commit = bound_commit r.holder.actor.project r.commit in
      { (plain (Action.Evidence { r with commit })) with attached = [ Json.str commit ] }
  | Message m -> plain (Action.Message m)
  | Init _ | Status | Messages _ | Restore _ | Bundle _ -> Fault.invalid "Expected a mutation"
