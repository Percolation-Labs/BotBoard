(* Git effects surround one shared pure planning rule implementation. *)
open Plan_history
open Plan_rules

let require condition reason = if not condition then Fault.conflict reason

let active (state : Domain.t) project =
  List.fold_left
    (fun acc (card : Domain.card) ->
      match card.holding with
      | Some h when card.project = project && card.status = Domain.Doing ->
          HolderSet.add { Holder.agent = h.agent; card = card.id; attempt = h.attempt } acc
      | _ -> acc)
    HolderSet.empty state.cards

let registered (state : Domain.t) project =
  List.fold_left
    (fun acc (agent : Domain.agent) ->
      if agent.project = project then StringSet.add agent.id acc else acc)
    StringSet.empty state.agents

let state_at parent = Codec.decode (Json.parse (Store.content (parent ^ ":state.json")))

let create roster =
  let source =
    Process.git [ "rev-list"; "HEAD" ]
    |> String.split_on_char '\n'
    |> List.filter (( <> ) "")
    |> StringSet.of_list
  in
  let ancestor base commit =
    Process.run [ "git"; "merge-base"; "--is-ancestor"; base; commit ] |> Process.succeeded
  in
  Plan_rules.create ~roster:(StringSet.of_list roster) ~source ~ancestor

let apply_message cycle project state agent target body =
  require (target = "all") "planning message must be public to project; send to all";
  Plan_rules.message cycle ~registered:(registered state project) ~live:(active state project)
    ~agent body

let is_plan_v1 body = match split_ws ~maxsplit:1 body with "plan.v1" :: _ -> true | _ -> false

let is_retract args =
  match args with
  | "say" :: _ :: _ :: _ :: body :: _ -> (
      match split_ws ~maxsplit:2 body with "plan.v1" :: "retract" :: _ -> true | _ -> false)
  | _ -> false

let retractions (records : record array) =
  let earlier = Hashtbl.create (Array.length records) in
  Array.iteri (fun index r -> Hashtbl.replace earlier r.operation (index, r.args)) records;
  let removed = ref StringSet.empty in
  for index = Array.length records - 1 downto 0 do
    let r = records.(index) in
    if not (StringSet.mem r.operation !removed) then
      match r.args with
      | "say" :: _ :: actor :: target :: body :: _ -> (
          let words = split_ws ~maxsplit:3 body in
          match words with
          | "plan.v1" :: "retract" :: rest ->
              require (List.length rest = 2) "retraction needs operation ID and reason";
              let target_op = List.hd rest in
              let target_idx, original =
                match Hashtbl.find_opt earlier target_op with
                | Some pair -> pair
                | None -> Fault.conflict "retraction must name an earlier operation"
              in
              require (target_idx < index) "retraction must name an earlier operation";
              let same_sender_plan =
                match original with
                | "say" :: _ :: orig_actor :: _ :: orig_body :: _ ->
                    target = "all" && orig_actor = actor && is_plan_v1 orig_body
                | _ -> false
              in
              require same_sender_plan "only the original sender can retract a planning message";
              removed := StringSet.add target_op !removed
          | _ -> ())
      | _ -> ()
  done;
  !removed

let handle_event ~planning_only cycle project r =
  match r.args with
  | "say" :: _ :: agent :: target :: body :: _ when is_plan_v1 body ->
      apply_message cycle project (state_at r.parent) agent target body
  | ("evidence" | "finish") :: _ when not planning_only ->
      let commit =
        match (r.attached, List.nth_opt r.args 5) with
        | `String oid :: _, _ -> oid
        | _, Some oid -> oid
        | _ -> Fault.conflict "malformed check or finish event"
      in
      Plan_rules.work cycle commit
  | _ -> ()

let replay ~planning_only ~start cycle project records removed =
  Array.iteri
    (fun index r ->
      if index >= start && not (StringSet.mem r.operation removed || is_retract r.args) then
        try handle_event ~planning_only cycle project r
        with Fault.E (Fault.Conflict message) ->
          Fault.conflict ("Operation " ^ r.operation ^ ": " ^ message))
    records

let audit ~project ~roster =
  Domain.id project;
  List.iter Domain.id roster;
  let authority, records = Plan_history.read project in
  let removed = retractions records in
  let cycle = create roster in
  replay ~planning_only:false ~start:0 cycle project records removed;
  require (Plan_rules.opened cycle)
    "no complete agreement; obtain required agreements and open the design";
  let ci_breaks =
    Array.to_list records
    |> List.filter_map (fun r ->
        match r.args with
        | "say" :: _ :: actor :: _ :: body :: _ when Ci_break.is_ci_break body -> (
            try Some (Ci_break.json ~operation:r.operation ~actor (Ci_break.parse body))
            with Fault.E _ -> None)
        | _ -> None)
  in
  let events = Array.to_list (Array.map (fun r -> r.row) records) in
  Json.obj
    [
      ("authority", Json.str authority);
      ("project", Json.str project);
      ("open_design", Json.str (Plan_rules.design cycle));
      ("reviewers", Json.arr (List.map Json.str (Plan_rules.reviewers cycle)));
      ( "retracted",
        Json.arr
          (Array.to_list records
          |> List.filter_map (fun r ->
              if StringSet.mem r.operation removed then Some (Json.str r.operation) else None)) );
      ("ci_breaks", Json.arr ci_breaks);
      ("events", Json.arr events);
    ]

let latest_cycle records removed =
  let start = ref 0 in
  Array.iteri
    (fun index r ->
      if not (StringSet.mem r.operation removed) then
        match r.args with
        | "say" :: _ :: _ :: _ :: body :: _ -> (
            match split_ws ~maxsplit:2 body with
            | "plan.v1" :: "schematic" :: _ -> start := index
            | _ -> ())
        | _ -> ())
    records;
  !start

let preflight ~project ~parent ~state (message : Action.message) =
  if Ci_break.is_ci_break message.text then (
    require (message.project = project) "CI break project mismatch";
    let entry = Ci_break.validate ~state ~project ~target:message.target ~text:message.text in
    let exists =
      Process.run [ "git"; "rev-parse"; "--verify"; "--quiet"; entry.commit ^ "^{commit}" ]
      |> Process.succeeded
    in
    require exists ("unknown source commit " ^ entry.commit ^ "; use a valid local Git commit"))
  else if is_plan_v1 message.text then (
    require (message.project = project) "planning project mismatch";
    let records = Plan_history.read_at ~project ~tip:parent in
    let candidate =
      {
        operation = "<pending>";
        parent;
        args = [ "say"; project; message.actor; message.target; message.text ];
        attached = [];
        row = `Null;
      }
    in
    let removed = retractions (Array.append records [| candidate |]) in
    if not (is_retract candidate.args) then (
      let cycle = create [] in
      replay ~planning_only:true ~start:(latest_cycle records removed) cycle project records removed;
      apply_message cycle project state message.actor message.target message.text))

let run = function
  | "audit" :: project :: roster | "board" :: "audit" :: project :: roster ->
      Some (audit ~project ~roster)
  | [ "audit" ] | [ "board"; "audit" ] ->
      Fault.invalid "Usage: bb board audit <project> [reviewer...]"
  | _ -> None
