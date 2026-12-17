open Domain
let receipt state operation request =
  match List.find_opt (fun (r:receipt)->r.id=operation) state.receipts with
  | None -> None
  | Some r -> if r.request<>request then Fault.conflict "Operation ID already used for a different request"; Some r.result
let require = function None -> Fault.invalid "No board; run bb init first" | Some x -> x
let tree_missing parent prefix = match parent with None->true | Some p ->
  match Process.run ["git";"cat-file";"-e";p^":"^prefix] with 0,_,_->false|_->true
let mutate store operation request action trees =
  let tip,state=require (Store.read store) in
  match receipt state operation request with Some r->r | None ->
  let decision=Transition.apply ~operation action state in
  let result=Json.obj ["operation_id",Json.str operation;"result",decision.output] in
  let state={decision.state with receipts={id=operation;request;result}::state.receipts} in
  let event=Json.obj ["format",`Int 0;"operation_id",Json.str operation;"expected_board",Json.str tip;"request",Json.parse request] in
  let trees=List.filter (fun (prefix,_)->tree_missing (Some tip) prefix) trees in
  let candidate=Store.commit store ~parent:(Some tip) ~state ~event ~trees in
  if Store.publish store ~parent:(Some tip) ~candidate then result else
    (try let _,fresh=require (Store.read store) in match receipt fresh operation request with
      | Some r->r | None->Fault.conflict ("Board moved; inspect and retry with --operation "^operation)
     with Fault.E (Fault.Io _) -> Fault.io ("Publication outcome unknown; retry with --operation "^operation))
let init remote =
  let git_initialized=Store.ensure_repository ~create:(remote=None) in
  Store.configure remote;
  let store=Store.connect () in
  match Store.read store with
  | Some (_,state) -> ignore state; Json.obj ["authority",Json.str (Store.authority store);"initialized",`Bool false;"git_initialized",`Bool git_initialized]
  | None ->
    let event=Json.obj ["kind",Json.str "initialized";"format",`Int 0] in
    let candidate=Store.commit store ~parent:None ~state:Domain.empty ~event ~trees:[] in
    if not (Store.publish store ~parent:None ~candidate) then
      (match Store.read store with Some _ -> () | None -> Fault.io "Initialization was not accepted; inspect authority and retry");
    Json.obj ["authority",Json.str (Store.authority store);"initialized",`Bool true;"git_initialized",`Bool git_initialized]
let source () = Store.source_commit "HEAD"
let bound_commit project_id spec =
  let oid=Store.source_commit spec in
  let _,state=require (Store.read (Store.connect ())) in
  let project=List.find_opt (fun (p:project)->p.id=project_id) state.projects in
  (match project with None->Fault.invalid "Unknown project" | Some p ->
   let roots=Process.git ["rev-list";"--max-parents=0";oid] in
   if roots<>p.source then Fault.conflict "Commit does not belong to the registered source history"); oid
let prepare args =
  let open Transition in
  match args with
  | ["project";("register"|"configure" as command);p;bundle;map] ->
    let tree=Capture.bundle bundle in
    let settings=Json.parse (Process.read map) in
    let root=Process.git ["rev-list";"--max-parents=0";source ()] in
    let project=Domain.project_input p root tree settings in
    let tracked=Process.git_raw ["ls-tree";"-rz";"--name-only";source ()] |> String.split_on_char '\000' in
    let owned=List.concat_map snd project.modules in
    List.iter (fun path->if path<>"" && not (List.mem path owned) then Fault.invalid ("Unmapped tracked file: "^path)) tracked;
    (if command="register" then Project project else Configure project),["bundles/"^tree,tree],[Json.str tree;Codec.project project]
  | ["agent";"register";p;a;name] -> Agent(p,a,name),[],[]
  | "card"::"create"::p::c::title::acceptance::modules -> Create(p,c,title,acceptance,modules),[],[]
  | ["claim";p;c;a] -> Claim(p,c,a),[],[]
  | ["wait";p;c;a;attempt;reason] -> Work(p,c,a,attempt,"wait",reason),[],[]
  | ["resume";p;c;a;attempt] -> Work(p,c,a,attempt,"resume",""),[],[]
  | ["hand-back";p;c;a;attempt;dir] -> ignore (bound_commit p "HEAD"); let tree=Capture.checkpoint dir in Work(p,c,a,attempt,"hand-back",tree),["checkpoints/"^tree,tree],[Json.str tree]
  | ["finish";p;c;a;attempt;commit] -> let oid=bound_commit p commit in Work(p,c,a,attempt,"finish",oid),[],[Json.str oid]
  | ["acquire";p;c;a;attempt;kind;name] -> Acquire(p,c,a,attempt,kind,name),[],[]
  | ["evidence";p;c;a;attempt;commit;check;outcome] -> let oid=bound_commit p commit in Evidence(p,c,a,attempt,oid,check,outcome),[],[Json.str oid]
  | ["say";p;a;target;text] -> Message(p,a,target,text),[],[]
  | _ -> Fault.invalid "Unknown command or arguments; run bb --help"
let run ~operation args =
  match args with
  | ["init"] -> init None
  | ["init";"--remote";remote] -> init (Some remote)
  | ["status"] -> let store=Store.connect () in let tip,state=require (Store.read store) in
    Json.obj ["authority",Json.str (Store.authority store);"board_commit",Json.str tip;"state",Codec.encode state]
  | ["messages";p] -> let _,state=require (Store.read (Store.connect ())) in
    Json.arr (List.filter (fun (m:message)->m.project=p) state.messages |> List.map Codec.message)
  | ["restore";p;c;destination] -> let _,state=require (Store.read (Store.connect ())) in
    let card=Transition.find_card state p c in
    (match card.checkpoint with None->Fault.invalid "Card has no checkpoint" | Some oid->Capture.restore oid destination);
    Json.obj ["restored",Json.str destination]
  | ["bundle";p;destination] -> let tip,state=require (Store.read (Store.connect ())) in
    let project=List.find_opt (fun (x:project)->x.id=p) state.projects in
    (match project with None->Fault.invalid "Unknown project" | Some project ->
      let wrapper=Store.tree ["040000",project.bundle,"draft"] in ignore tip;Capture.restore wrapper destination);
    Json.obj ["bundle",Json.str destination]
  | _ ->
    let operation=Option.value ~default:(Process.uid ()) operation in Domain.id operation;
    let action,trees,attached=prepare args in
    let request=Json.encode (Json.obj ["args",Json.arr (List.map Json.str args);"attached",Json.arr attached]) in
    mutate (Store.connect ()) operation request action trees
