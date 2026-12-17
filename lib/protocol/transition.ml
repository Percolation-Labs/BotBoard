open Domain
type action =
 | Project of project | Configure of project | Agent of string * string * string
 | Create of string * string * string * string * string list
 | Claim of string * string * string
 | Work of string * string * string * string * string * string
 | Acquire of string * string * string * string * string * string
 | Evidence of string * string * string * string * string * string * string
 | Message of string * string * string * string
type result = { state:t; output:Json.t }
let find description predicate xs = match List.find_opt predicate xs with Some x->x | None->Fault.invalid ("Unknown "^description)
let project (s:t) p = find "project" (fun (x:project)->x.id=p) s.projects
let agent (s:t) p a = ignore (find "agent" (fun (x:agent)->x.project=p && x.id=a) s.agents)
let find_card (s:t) p c = find "card" (fun (x:card)->x.project=p && x.id=c) s.cards
let output state value = {state;output=value}
let save (s:t) (c:card) =
  let cards=c::List.filter (fun (x:card)->x.project<>c.project || x.id<>c.id) s.cards in
  output {s with cards} (Codec.card c)
let holder (c:card) actor attempt = match c.holding with
 | Some h when h.agent=actor && h.attempt=attempt -> h
 | _ -> Fault.conflict "Current holder and attempt required"
let remove_resources (s:t) p c = {s with resources=List.filter (fun (r:resource)->r.project<>p || r.card<>c) s.resources}
let nonempty s = if String.trim s="" then Fault.invalid "Text must not be empty"
let project_action (s:t) (p:project) =
  (match List.find_opt (fun (old:project)->old.id=p.id) s.projects with
   | Some old ->
     if old.source<>p.source then Fault.conflict "Project source identity cannot change";
     if old.modules<>p.modules && List.exists (fun (c:card)->c.project=p.id && c.holding<>None) s.cards then
       Fault.conflict "Cannot change project map while attempts are active"
   | None -> ());
  List.iter (fun (c:card) -> if c.project=p.id && List.exists (fun m->not (List.mem_assoc m p.modules)) c.modules then Fault.conflict "Project update would orphan card modules") s.cards;
  output {s with projects=p::List.filter (fun (x:project)->x.id<>p.id) s.projects} (Codec.project p)
let create (s:t) p c title acceptance modules =
  id c; nonempty title; nonempty acceptance;
  let proj=project s p in
  if List.exists (fun (x:card)->x.project=p && x.id=c) s.cards then Fault.conflict "Card already exists";
  if modules=[] || List.exists (fun m->not (List.mem_assoc m proj.modules)) modules then Fault.invalid "Card needs known modules";
  let active=List.filter (fun (x:card)->x.project=p && x.status<>Done) s.cards in
  if List.length active >= proj.cap then Fault.conflict "Project active-card cap reached";
  save s {project=p;id=c;title;acceptance;modules;status=Open;holding=None;checkpoint=None;reason=""}
let claim operation (s:t) p c a =
  agent s p a; let card=find_card s p c and proj=project s p in
  if card.status<>Open then Fault.conflict "Only open cards can be claimed";
  let holding=Some {agent=a;attempt=operation;bundle=proj.bundle;policy=proj.policy} in
  save s {card with status=Doing;holding;reason=""}
let finish (s:t) (card:card) (h:holding) commit =
  if card.status<>Doing then Fault.conflict "Finish requires doing state";
  let passed (e:evidence) = e.project=card.project && e.card=card.id && e.attempt=h.attempt && e.commit=commit && e.outcome="passed" && (h.policy<>Central || e.check="central") in
  if h.policy<>Commit && not (List.exists passed s.evidence) then Fault.conflict "Matching passed evidence required by pinned finish policy";
  save (remove_resources s card.project card.id) {card with status=Done;holding=None;reason="delivered "^commit}
let work (s:t) p c actor attempt kind value =
  let card=find_card s p c in let h=holder card actor attempt in
  match kind with
  | "wait" when card.status=Doing -> nonempty value; save s {card with status=Waiting;reason=value}
  | "resume" when card.status=Waiting -> save s {card with status=Doing;reason=""}
  | "hand-back" -> save (remove_resources s p c) {card with status=Open;holding=None;checkpoint=Some value;reason="checkpoint captured"}
  | "finish" -> finish s card h value
  | _ -> Fault.conflict "Invalid card transition"
let acquire (s:t) p c actor attempt kind name =
  let card=find_card s p c in ignore (holder card actor attempt);
  let proj=project s p in
  let allowed = match kind with
  | "file" -> path name; List.exists (fun m->List.mem name (List.assoc m proj.modules)) card.modules
  | "contract" -> List.mem name card.modules
  | _ -> Fault.invalid "Resource kind must be file or contract" in
  if not allowed then Fault.conflict "Resource outside permitted surface";
  if List.exists (fun (r:resource)->r.project=p && r.kind=kind && r.name=name && r.attempt<>attempt) s.resources then Fault.conflict "Resource held by another attempt";
  let resources={project=p;card=c;attempt;kind;name}::List.filter (fun (r:resource)->not (r.project=p && r.kind=kind && r.name=name)) s.resources in
  output {s with resources} (Json.obj ["resource",Json.str name;"attempt",Json.str attempt])
let evidence (s:t) p c actor attempt commit check outcome =
  ignore (holder (find_card s p c) actor attempt); nonempty check;
  if not (List.mem outcome ["passed";"failed";"skipped"]) then Fault.invalid "Outcome must be passed, failed or skipped";
  let previous=List.filter (fun (e:evidence)->not (e.project=p && e.card=c && e.attempt=attempt && e.commit=commit && e.check=check)) s.evidence in
  let evidence={project=p;card=c;attempt;commit;check;outcome}::previous in
  output {s with evidence} (Json.obj ["commit",Json.str commit;"check",Json.str check;"outcome",Json.str outcome])
let apply ~operation action (s:t) =
  id operation;
  match action with
  | Project p ->
    if List.exists (fun (old:project)->old.id=p.id) s.projects then Fault.conflict "Project already exists; use bb project configure to update it";
    project_action s p
  | Configure p -> ignore (project s p.id); project_action s p
  | Agent (p,a,name) -> ignore (project s p); id a; nonempty name;
    output {s with agents={project=p;id=a;name}::List.filter (fun (x:agent)->x.project<>p || x.id<>a) s.agents} (Json.obj ["agent",Json.str a])
  | Create (p,c,t,a,ms) -> create s p c t a ms
  | Claim (p,c,a) -> claim operation s p c a
  | Work (p,c,a,attempt,k,v) -> work s p c a attempt k v
  | Acquire (p,c,a,attempt,k,n) -> acquire s p c a attempt k n
  | Evidence (p,c,a,attempt,commit,check,outcome) -> evidence s p c a attempt commit check outcome
  | Message (p,a,target,text) -> agent s p a; if target<>"all" then agent s p target; nonempty text;
    let m={id=operation;project=p;actor=a;target;text} in output {s with messages=s.messages@[m]} (Codec.message m)
