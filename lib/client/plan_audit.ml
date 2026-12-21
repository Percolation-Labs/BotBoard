(* Native OCaml PLAN-1 audit: replay local board and source histories without checkout or Python. *)

module StringSet = Set.Make (String)

module Holder = struct
  type t = { agent : string; card : string; attempt : string }

  let compare a b =
    match String.compare a.agent b.agent with
    | 0 -> (
        match String.compare a.card b.card with 0 -> String.compare a.attempt b.attempt | c -> c)
    | c -> c
end

module HolderSet = Set.Make (Holder)

let require condition reason = if not condition then Fault.conflict reason
let is_space = function ' ' | '\t' | '\n' | '\r' | '\x0b' | '\x0c' -> true | _ -> false

(* Matches Python str.split(maxsplit=...) whitespace splitting exactly. *)
let split_ws ?maxsplit s =
  let len = String.length s in
  let rec skip_ws i = if i < len && is_space s.[i] then skip_ws (i + 1) else i in
  let rec scan_word i = if i < len && not (is_space s.[i]) then scan_word (i + 1) else i in
  let rec loop acc remaining i =
    let i = skip_ws i in
    if i >= len then List.rev acc
    else
      match remaining with
      | Some 0 -> List.rev (String.sub s i (len - i) :: acc)
      | _ ->
          let j = scan_word i in
          let word = String.sub s i (j - i) in
          let next_rem = Option.map (fun n -> n - 1) remaining in
          loop (word :: acc) next_rem j
  in
  loop [] maxsplit 0

let nth_exn xs i reason = match List.nth_opt xs i with Some v -> v | None -> Fault.conflict reason

let active parent project =
  let state = Json.parse (Store.content (parent ^ ":state.json")) in
  let cards = Json.list (Json.field "cards" state) in
  List.fold_left
    (fun acc card ->
      if
        Json.string (Json.field "project" card) = project
        && Json.string (Json.field "status" card) = "doing"
      then
        let holding = Json.field "holding" card in
        HolderSet.add
          {
            Holder.agent = Json.string (Json.field "agent" holding);
            card = Json.string (Json.field "id" card);
            attempt = Json.string (Json.field "attempt" holding);
          }
          acc
      else acc)
    HolderSet.empty cards

type cycle = {
  roster : StringSet.t;
  source : StringSet.t;
  mutable owner : Holder.t option;
  mutable sketch : string;
  mutable design : string;
  mutable needed : StringSet.t;
  approvals : (string, Holder.t) Hashtbl.t;
  mutable opened : bool;
  mutable disputed : bool;
}

let create_cycle roster source =
  {
    roster;
    source;
    owner = None;
    sketch = "";
    design = "";
    needed = StringSet.empty;
    approvals = Hashtbl.create 8;
    opened = false;
    disputed = false;
  }

let descendant cycle base commit =
  require (StringSet.mem commit cycle.source) "expected full commit reachable from HEAD";
  let result = Process.run [ "git"; "merge-base"; "--is-ancestor"; base; commit ] in
  require (Process.succeeded result) "source predates or diverges from agreement"

let proposal cycle commit detail =
  descendant cycle cycle.sketch commit;
  let reviewers = split_ws detail in
  let needed = StringSet.of_list reviewers in
  require (List.length reviewers = StringSet.cardinal needed) "duplicate reviewer";
  require
    (StringSet.is_empty cycle.roster || StringSet.equal cycle.roster needed)
    "unexpected reviewer roster";
  cycle.needed <- needed;
  cycle.design <- commit;
  Hashtbl.clear cycle.approvals;
  cycle.disputed <- false

let review cycle phase actor commit live =
  require (commit = cycle.design) "wrong design revision";
  if phase = "object" then cycle.disputed <- true
  else (
    require (not cycle.disputed) "publish revised design after objection";
    if phase = "agree" then (
      require (StringSet.mem actor.Holder.agent cycle.needed) "unexpected approval";
      Hashtbl.replace cycle.approvals actor.Holder.agent actor)
    else (
      require (phase = "open") "unknown phase";
      let approved_agents =
        Hashtbl.fold (fun k _ acc -> StringSet.add k acc) cycle.approvals StringSet.empty
      in
      require (StringSet.equal cycle.needed approved_agents) "missing agreement";
      let all_live =
        Hashtbl.fold (fun _ holder ok -> ok && HolderSet.mem holder live) cycle.approvals true
      in
      require all_live "stale reviewer";
      cycle.opened <- true))

let work cycle commit =
  require cycle.opened "work before agreement";
  descendant cycle cycle.design commit

let handle_message cycle agent body live =
  let phase, card, attempt, commit, detail =
    match split_ws ~maxsplit:5 body with
    | [ _; phase; card; attempt; commit; detail ] -> (phase, card, attempt, commit, detail)
    | _ -> Fault.conflict "malformed planning message"
  in
  let actor = { Holder.agent; card; attempt } in
  require (HolderSet.mem actor live) "inactive attempt";
  require (StringSet.mem commit cycle.source) "unknown source commit";
  if phase = "schematic" then (
    require (cycle.owner = None || cycle.opened) "unfinished cycle";
    cycle.owner <- Some actor;
    cycle.sketch <- commit;
    cycle.design <- "";
    cycle.opened <- false)
  else (
    require (cycle.owner <> None) "schematic required first";
    if phase = "iteration" then work cycle commit
    else (
      require (not cycle.opened) "start a new schematic before revising";
      if phase = "design" || phase = "open" then
        require (cycle.owner = Some actor) "wrong coordinator";
      if phase = "proposal" then descendant cycle cycle.sketch commit
      else if phase = "design" then proposal cycle commit detail
      else review cycle phase actor commit live))

let handle_event cycle args attached parent project =
  match args with
  | "say" :: _ :: agent :: target :: body :: _ -> (
      match split_ws ~maxsplit:1 body with
      | "plan.v1" :: _ ->
          require (target = "all") "planning message must be public to project";
          handle_message cycle agent body (active parent project)
      | _ -> ())
  | ("evidence" | "finish") :: _ ->
      let commit =
        match attached with
        | `String oid :: _ -> oid
        | _ -> nth_exn args 5 "malformed check or finish event"
      in
      work cycle commit
  | _ -> ()

type record = {
  operation : string;
  parent : string;
  args : string list;
  attached : Json.t list;
  row : Json.t;
}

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

let is_initialized event =
  let fields = Json.fields event in
  List.length fields = 2
  && List.assoc_opt "kind" fields = Some (`String "initialized")
  && List.assoc_opt "format" fields = Some (`Int 0)

let audit ~project ~roster =
  Domain.id project;
  List.iter Domain.id roster;
  let store = Store.connect () in
  let tip, _ =
    match Store.read store with
    | Some pair -> pair
    | None -> Fault.invalid "No board; run bb init first"
  in
  let source =
    Process.git [ "rev-list"; "HEAD" ]
    |> String.split_on_char '\n'
    |> List.filter (( <> ) "")
    |> StringSet.of_list
  in
  let history =
    Process.git [ "log"; "--reverse"; "--first-parent"; "--format=%H %cI"; tip ]
    |> String.split_on_char '\n'
    |> List.filter (( <> ) "")
  in
  let parent = ref "" in
  let records_rev = ref [] in
  List.iter
    (fun line ->
      let revision, date =
        match split_ws ~maxsplit:1 line with
        | [ r; d ] -> (r, d)
        | _ -> Fault.conflict "malformed board history entry"
      in
      let event = Json.parse (Store.content (revision ^ ":event.json")) in
      if !parent = "" then (
        require (is_initialized event) "missing initialization";
        parent := revision)
      else
        let expected = Json.string (Json.field "expected_board" event) in
        require (expected = !parent) "discontinuous board";
        let req = Json.field "request" event in
        let args = List.map Json.string (Json.list (Json.field "args" req)) in
        let attached = Json.list (Json.field "attached" req) in
        let operation = Json.string (Json.field "operation_id" event) in
        let idx = match args with ("agent" | "project" | "card") :: _ -> 2 | _ -> 1 in
        (if nth_exn args idx "malformed board request" = project then
           let row =
             Json.obj
               [
                 ("board", Json.str revision);
                 ("date", Json.str date);
                 ("operation", Json.str operation);
                 ("args", Json.arr (List.map Json.str args));
                 ("attached", Json.arr attached);
               ]
           in
           records_rev := { operation; parent = !parent; args; attached; row } :: !records_rev);
        parent := revision)
    history;
  let records = Array.of_list (List.rev !records_rev) in
  let removed = retractions records in
  let cycle = create_cycle (StringSet.of_list roster) source in
  let retracted_rev = ref [] in
  Array.iter
    (fun r ->
      if StringSet.mem r.operation removed then retracted_rev := r.operation :: !retracted_rev
      else if not (is_retract r.args) then handle_event cycle r.args r.attached r.parent project)
    records;
  require cycle.opened "no complete agreement";
  let events = Array.to_list (Array.map (fun r -> r.row) records) in
  let reviewers = StringSet.elements cycle.needed in
  Json.obj
    [
      ("authority", Json.str (Store.authority store));
      ("project", Json.str project);
      ("open_design", Json.str cycle.design);
      ("reviewers", Json.arr (List.map Json.str reviewers));
      ("retracted", Json.arr (List.map Json.str (List.rev !retracted_rev)));
      ("events", Json.arr events);
    ]

let run = function
  | "audit" :: project :: roster | "board" :: "audit" :: project :: roster ->
      Some (audit ~project ~roster)
  | [ "audit" ] | [ "board"; "audit" ] ->
      Fault.invalid "Usage: bb board audit <project> [reviewer...]"
  | _ -> None
