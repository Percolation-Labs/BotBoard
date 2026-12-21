module StringSet = Set.Make (String)

module Holder = struct
  type t = { agent : string; card : string; attempt : string }

  let compare a b = compare (a.agent, a.card, a.attempt) (b.agent, b.card, b.attempt)
end

module HolderSet = Set.Make (Holder)

let require condition reason = if not condition then Fault.conflict reason
let is_space = function ' ' | '\t' | '\n' | '\r' | '\x0b' | '\x0c' -> true | _ -> false

let split_ws ?maxsplit s =
  let len = String.length s in
  let rec skip i = if i < len && is_space s.[i] then skip (i + 1) else i in
  let rec word i = if i < len && not (is_space s.[i]) then word (i + 1) else i in
  let rec loop acc remaining i =
    let i = skip i in
    if i >= len then List.rev acc
    else
      match remaining with
      | Some 0 -> List.rev (String.sub s i (len - i) :: acc)
      | _ ->
          let j = word i in
          loop (String.sub s i (j - i) :: acc) (Option.map (fun n -> n - 1) remaining) j
  in
  loop [] maxsplit 0

type t = {
  roster : StringSet.t;
  source : StringSet.t;
  ancestor : string -> string -> bool;
  mutable owner : Holder.t option;
  mutable sketch : string;
  mutable revision : string;
  mutable needed : StringSet.t;
  approvals : (string, Holder.t) Hashtbl.t;
  mutable is_open : bool;
  mutable disputed : bool;
}

let create ~roster ~source ~ancestor =
  {
    roster;
    source;
    ancestor;
    owner = None;
    sketch = "";
    revision = "";
    needed = StringSet.empty;
    approvals = Hashtbl.create 8;
    is_open = false;
    disputed = false;
  }

let opened cycle = cycle.is_open
let design cycle = cycle.revision
let reviewers cycle = StringSet.elements cycle.needed
let names set = String.concat ", " (StringSet.elements set)

let descendant cycle base commit =
  require (StringSet.mem commit cycle.source) "expected full commit reachable from HEAD";
  require (cycle.ancestor base commit)
    "source predates or diverges from agreement; use a descendant of the agreed source commit"

let proposal cycle registered commit detail =
  descendant cycle cycle.sketch commit;
  let reviewers = split_ws detail in
  let needed = StringSet.of_list reviewers in
  require
    (List.length reviewers = StringSet.cardinal needed)
    "duplicate reviewer; list each ID once";
  let unknown = StringSet.diff needed registered in
  require (StringSet.is_empty unknown)
    ("unknown reviewers: " ^ names unknown ^ "; register them first");
  require
    (StringSet.is_empty cycle.roster || StringSet.equal cycle.roster needed)
    ("unexpected reviewer roster; expected: " ^ names cycle.roster ^ "; received: " ^ names needed);
  cycle.needed <- needed;
  cycle.revision <- commit;
  Hashtbl.clear cycle.approvals;
  cycle.disputed <- false

let open_cycle cycle live =
  let approved =
    Hashtbl.fold (fun k _ acc -> StringSet.add k acc) cycle.approvals StringSet.empty
  in
  let missing = StringSet.diff cycle.needed approved in
  require (StringSet.is_empty missing)
    ("missing agreement from: " ^ names missing
   ^ "; each reviewer must agree under their own active attempt");
  let stale =
    Hashtbl.fold
      (fun agent holder acc -> if HolderSet.mem holder live then acc else agent :: acc)
      cycle.approvals []
    |> List.sort String.compare
  in
  require (stale = [])
    ("stale reviewer: " ^ String.concat ", " stale
   ^ "; obtain agreement from active reviewer attempts");
  cycle.is_open <- true

let review cycle phase actor commit live =
  require (cycle.revision <> "") "design required first; publish the reviewer roster before review";
  require (commit = cycle.revision) ("wrong design revision; expected " ^ cycle.revision);
  if phase = "object" then cycle.disputed <- true
  else (
    require (not cycle.disputed) "publish revised design after objection";
    if phase = "agree" then (
      require
        (StringSet.mem actor.Holder.agent cycle.needed)
        ("unexpected approval; expected reviewers: " ^ names cycle.needed);
      Hashtbl.replace cycle.approvals actor.Holder.agent actor)
    else (
      require (phase = "open")
        "unknown phase; use schematic, proposal, design, agree, object, open or iteration";
      open_cycle cycle live))

let work cycle commit =
  require cycle.is_open
    "work before agreement; obtain the required agreements and open design before further work";
  descendant cycle cycle.revision commit

let advance cycle ~registered ~live actor phase commit detail =
  if phase = "schematic" then (
    require
      (cycle.owner = None || cycle.is_open)
      "unfinished cycle; complete review or explicitly retract the mistaken planning message";
    cycle.owner <- Some actor;
    cycle.sketch <- commit;
    cycle.revision <- "";
    cycle.is_open <- false)
  else (
    require (cycle.owner <> None)
      "schematic required first; publish a schematic under your active attempt";
    if phase = "iteration" then work cycle commit
    else (
      require (not cycle.is_open) "start a new schematic before revising";
      if phase = "design" || phase = "open" then
        require (cycle.owner = Some actor)
          "wrong coordinator; the schematic holder must publish design and open";
      if phase = "proposal" then descendant cycle cycle.sketch commit
      else if phase = "design" then proposal cycle registered commit detail
      else review cycle phase actor commit live))

let message cycle ~registered ~live ~agent body =
  let phase, card, attempt, commit, detail =
    match split_ws ~maxsplit:5 body with
    | [ "plan.v1"; phase; card; attempt; commit; detail ] -> (phase, card, attempt, commit, detail)
    | _ ->
        Fault.conflict
          "malformed planning message; use bb plan PHASE PROJECT CARD AGENT ATTEMPT COMMIT DETAIL"
  in
  let actor = { Holder.agent; card; attempt } in
  require (HolderSet.mem actor live)
    ("inactive attempt " ^ agent ^ "/" ^ card ^ "/" ^ attempt
   ^ "; claim or resume your own card first");
  require
    (StringSet.mem commit cycle.source)
    ("unknown source commit " ^ commit ^ "; use a full commit reachable from HEAD");
  advance cycle ~registered ~live actor phase commit detail
