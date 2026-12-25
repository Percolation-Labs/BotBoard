open Yojson.Safe.Util

type item = {
  id : string;
  kind : string;
  name : string;
  summary : string;
  src : string;
  dst : string;
  parent : string;
  checks : string list;
  risks : string list;
  edge_kind : string;
  status : string;
  detail : string;
  module_id : string;
  files : string list;
  interfaces : string list;
}

let str k v = member k v |> to_string
let array k v = member k v |> to_list
let strings k v = List.map to_string (array k v)
let texts xs = `List (List.map (fun s -> `String s) xs)

let json i : Yojson.Safe.t =
  `Assoc
    [
      ("id", `String i.id);
      ("kind", `String i.kind);
      ("name", `String i.name);
      ("summary", `String i.summary);
      ("from", `String i.src);
      ("to", `String i.dst);
      ("parent", `String i.parent);
      ("checks", texts i.checks);
      ("risks", texts i.risks);
      ("edgeKind", `String i.edge_kind);
      ("status", `String i.status);
      ("detail", `String i.detail);
      ("module", `String i.module_id);
      ("files", texts i.files);
      ("interfaces", texts i.interfaces);
    ]

let make ?(src = "") ?(dst = "") ?(parent = "") ?(checks = []) ?(risks = [])
    ?(edge_kind = "") ?(module_id = "") ?(files = []) ?(interfaces = []) kind id
    name summary =
  {
    kind;
    id;
    name;
    summary;
    src;
    dst;
    parent;
    checks;
    risks;
    edge_kind;
    status = "unknown";
    detail = "";
    module_id;
    files;
    interfaces;
  }

let title = String.capitalize_ascii

let architecture graph =
  let node (n : Project_map.node) =
    make ~parent:n.parent ~checks:n.checks ~risks:n.risks ~module_id:n.module_id
      ~files:n.files ~interfaces:n.interfaces "node" n.id n.name n.summary
  in
  let edge (e : Project_map.edge) =
    make ~src:e.source ~dst:e.target ~checks:e.checks ~risks:e.risks
      ~edge_kind:e.kind "edge" e.id e.name e.summary
  in
  let clauses = graph.Project_map.nodes |> List.concat_map (fun (n : Project_map.node) ->
    List.mapi (fun index summary ->
      make ~parent:n.id ~module_id:n.module_id ~checks:n.checks "claim"
        (n.id ^ "/" ^ string_of_int (index+1))
        (n.name ^ " · clause " ^ string_of_int (index+1)) summary) n.clauses) in
  (List.map node graph.nodes @ List.map edge graph.edges @ clauses, graph.warning)

let holdings project state =
  let resources = array "resources" state in
  let one card =
    let id = str "id" card and h = member "holding" card in
    let modules = strings "modules" card in
    if str "project" card <> project || h = `Null then []
    else
      let who = str "agent" h and attempt = str "attempt" h in
      let held = List.filter (fun r -> str "attempt" r = attempt) resources in
      let summary =
        Printf.sprintf "%s holds %s for %s (%d claimed resources). %s" who id
          (String.concat ", " modules)
          (List.length held) (str "acceptance" card)
      in
      modules
      |> List.map (fun parent ->
          make ~parent ~module_id:parent "claim"
            ("bb/" ^ parent ^ "/" ^ id ^ "/" ^ attempt)
            (title id ^ " · " ^ who) summary)
  in
  List.concat_map one (array "cards" state)

let evidence project state commit =
  let short = String.sub commit 0 (min 8 (String.length commit)) in
  let match_run e =
    str "project" e = project
    && str "commit" e = commit
    && str "outcome" e <> "skipped"
  in
  array "evidence" state |> List.filter match_run
  |> List.map (fun e ->
      let card = str "card" e in
      let detail =
        if card = "exercise" then "Recorded by BotBoard for " ^ short
        else "Recorded on card " ^ card ^ " for " ^ short
      in
      (str "check" e, (str "outcome" e, detail)))

let is_auto specs key =
  match List.assoc_opt key specs with
  | Some (spec : Project_map.check_spec) -> spec.auto
  | None -> true

let draft i = String.starts_with ~prefix:"draft/" i.id

let project ?(specs = []) results i =
  if draft i then i
  else
    match i.checks with
  | [] -> i
  | [ key ] -> (
      match List.assoc_opt key results with
      | Some (status, detail) -> { i with status; detail }
      | None -> i)
  | keys ->
      let entries =
        List.map
          (fun key ->
            match List.assoc_opt key results with
            | Some (status, detail) -> (key, status, detail)
            | None -> (key, "unknown", "Not yet run."))
          keys
      in
      let statuses = List.map (fun (_, s, _) -> s) entries in
      let autos = List.filter (fun (k, _, _) -> is_auto specs k) entries in
      let status =
        if List.mem "running" statuses then "running"
        else if List.mem "failed" statuses then "failed"
        else if List.mem "unrecorded" statuses then "unrecorded"
        else if autos <> [] && List.for_all (fun (_, s, _) -> s = "passed") autos
        then "passed"
        else if autos = [] && List.for_all (fun (_, s, _) -> s = "passed") entries
        then "passed"
        else "unknown"
      in
      let detail =
        if List.for_all (fun (_, s, _) -> s = "unknown") entries then ""
        else
          entries
          |> List.map (fun (key, st, d) ->
                 if d = "" then key ^ ": " ^ st else key ^ ": " ^ d)
          |> String.concat "\n\n"
      in
      { i with status; detail }

let check_catalog ?(durations = []) ~specs ~items results =
  let seen = Hashtbl.create 32 in
  let ordered = ref [] in
  let add name =
    if name <> "" && not (Hashtbl.mem seen name) then (
      Hashtbl.add seen name ();
      ordered := name :: !ordered)
  in
  List.iter (fun (name, _) -> add name) specs;
  List.iter (fun (i : item) -> List.iter add i.checks) items;
  List.rev !ordered
  |> List.map (fun name ->
         let clock, auto, kind, summary =
           match List.assoc_opt name specs with
           | Some (spec : Project_map.check_spec) ->
               (Project_map.clock_to_string spec.clock, spec.auto, spec.kind, spec.summary)
           | None -> ("push", true, "", "")
         in
         let status, detail =
           match List.assoc_opt name results with
           | Some pair -> pair
           | None -> ("unknown", "")
         in
         let base =
           [
             ("name", `String name);
             ("clock", `String clock);
             ("auto", `Bool auto);
             ("kind", `String kind);
             ("summary", `String summary);
             ("status", `String status);
             ("detail", `String detail);
           ]
         in
         let fields =
           match List.assoc_opt name durations with
           | Some ms when ms >= 0 -> base @ [ ("durationMs", `Int ms) ]
           | _ -> base
         in
         `Assoc fields)

let find items target = List.find_opt (fun i -> i.id = target) items

let has_children items id =
  List.exists (fun item -> item.kind = "node" && item.parent = id) items

let requested_scope scope items action target hit =
  if action = "context" && target = "" then Some ""
  else match (action, hit) with
  | ("expand" | "context"), Some item
    when item.kind = "node" && has_children items target -> Some target
  | "show", Some item when item.kind = "node" && item.parent <> scope -> Some item.parent
  | _ -> None

let back ~scope ~(scope_history : string list) ~(history : Focus.view list)
    ~(items : item list) =
  match scope_history with
  | next :: rest -> ({Focus.initial with selected=next}, next, rest, history)
  | [] -> (match history with
    | [] -> (Focus.initial, scope, [], [])
    | previous :: rest ->
        let next = if previous.selected <> "" && find items previous.selected = None
          then Focus.initial else {previous with pending=""} in
        (next, "", [], rest))

let request_key action body =
  let fields = List.map fst (to_assoc body) in
  let allowed = (if action = "create_card" then ["card"] else [])
    @ (if action = "review_followup" then ["runId";"state";"title";"summary";"detail";"context"] else [])
    @ ["base";"revision";"requestId";"target";"query";"layout"] in
  if List.sort_uniq String.compare fields <> List.sort String.compare fields
     || List.exists (fun key -> not (List.mem key allowed)) fields then
    Error "Invalid command"
  else match member "requestId" body with
    | `String key when String.trim key <> "" && String.length key <= 128 -> Ok (String.trim key)
    | _ -> Error "A request ID is required"

let snapshot ~reader ~revision ~commit ~project ~scope ~modules ~map_warning
    ~items ~checks ~view ~mode ~message ~arrangement =
  let v = view in
  Yojson.Safe.to_string
    (`Assoc (Option.to_list (Option.map (fun value -> ("reader",value)) reader) @
       [ ("revision", `Int revision); ("commit", `String commit);
         ("project", `String project); ("scope", `String scope);
         ("modules", `List (List.map (fun id -> `Assoc ["id",`String id;"name",`String (title id)]) modules));
         ("mapWarning", `String map_warning); ("items", `List (List.map json items));
         ("checks", `List checks);
         ("selected", `String v.Focus.selected); ("mode", `String mode);
         ("query", `String v.query); ("results", texts v.results);
         ("message", `String message); ("pending", `String v.pending);
         ("layout", `String v.layout); ("arrangement", `String arrangement) ]))

let sections = [("commit","@history"); ("agent","@agents"); ("card","@cards"); ("review","@reviews"); ("spec","@specs"); ("decision","@decisions")]
let section id =
  match String.split_on_char '/' id with
  | key :: _ :: _ -> Option.value ~default:"" (List.assoc_opt key sections)
  | _ -> ""
let reserved query = List.exists (fun (_,q) -> q = query) sections

let record ?parent id name summary lines =
  { (make ?parent "claim" id name summary) with
    detail = String.concat "\n" (List.filter ((<>) "") lines) }

let holder card =
  match member "holding" card with
  | `Null -> ""
  | h -> "agent/" ^ str "agent" h

let assignment card =
  let reason = str "reason" card in
  str "status" card ^ (if reason = "" then "" else " · " ^ reason)

let model row = match member "model" row with `String s -> s | _ -> "undeclared"

let work project state =
  let history = Attempt_history.for_project project state in
  let rows key = array key state |> List.filter (fun x -> str "project" x = project) in
  let cards = rows "cards" and checks = rows "evidence" in
  let agent a =
    let id = "agent/" ^ str "id" a in
    let held = List.filter (fun c -> holder c = id) cards in
    let waiting = List.filter (fun c -> str "status" c = "waiting") held in
    let count = Printf.sprintf "%d held · %d waiting" (List.length held) (List.length waiting) in
    record id (title (str "id" a)) (String.concat " · " (str "name" a :: ("Model: " ^ model a) :: count :: List.map (str "title") held))
      (("BotBoard · " ^ project ^ " · Assignments only. Presence unknown.") ::
       List.map (fun c -> str "title" c ^ " · " ^ assignment c) held)
  in
  let card c =
    let id = str "id" c and parent = holder c in
    let who, attempt = match member "holding" c with
      | `Null -> ("","")
      | h -> (" · " ^ str "agent" h,"Attempt " ^ str "attempt" h ^ " · Model (self-reported): " ^ model h) in
    let evidence = checks |> List.filter (fun e -> str "card" e = id)
      |> List.take 6 |> List.map (fun e ->
        str "check" e ^ " · " ^ str "outcome" e ^ " · " ^ str "commit" e) in
    record ~parent ("card/" ^ id) (str "title" c) (id ^ " · " ^ str "status" c ^ who)
      (["BotBoard · " ^ project ^ " · " ^ String.concat ", " (strings "modules" c);
        assignment c; attempt; "Acceptance"; str "acceptance" c] @ history id @
       if evidence = [] then [] else "Recorded checks (up to six)" :: evidence)
  in
  List.map agent (rows "agents") @ List.map card cards

let field prefix line =
  if String.starts_with ~prefix line then
    Some (String.sub line (String.length prefix) (String.length line - String.length prefix) |> String.trim)
  else None

let source sha subject body =
  let lines = String.split_on_char '\n' body in
  let get prefix = Option.value ~default:"" (List.find_map (field prefix) lines) in
  let parent = "card/" ^ get "Card:" in
  let metadata = List.filter (fun line ->
    List.exists (fun prefix -> String.starts_with ~prefix line)
      ["Card:"; "Agent:"; "Acceptance:"; "Supersedes:"; "Evidence:"]) lines in
  let provenance text = text :: subject :: ("Git " ^ sha) :: metadata in
  let spec index text =
    let name, summary = match String.split_on_char ':' text with
      | k :: rest when rest <> [] -> (k, String.concat ":" rest |> String.trim)
      | _ -> (subject, text) in
    record ~parent ("spec/" ^ sha ^ "/" ^ string_of_int (index+1)) name summary
      (provenance ("Clause: " ^ text))
  in
  let decisions = match List.drop_while (fun l -> field "Decision:" l = None) lines with
    | [] -> []
    | first :: rest ->
        let text = String.concat "\n" (first :: List.take_while (fun l -> not (List.mem l metadata)) rest) in
        [record ~parent ("decision/" ^ sha) subject ("Git decision · " ^ String.sub sha 0 8)
           (provenance (String.trim text))] in
  decisions @ List.mapi spec (List.filter_map (field "Clause:") lines)

let search items query =
  if reserved (String.lowercase_ascii query) then List.filter (fun i -> section i.id = String.lowercase_ascii query) items else
  List.filter
    (fun i ->
      Focus.matches query
        (String.concat " "
           [ i.name; i.summary; i.id; i.kind; i.edge_kind; i.status; i.detail; i.module_id;
             String.concat " " i.files; String.concat " " i.interfaces ]))
    items

let brief commit i criterion =
  let subject = if i.kind = "edge" then i.src ^ " → " ^ i.dst else i.id in
  let subject =
    if i.kind = "edge" && i.edge_kind <> "" then
      subject ^ " (" ^ i.edge_kind ^ ")"
    else subject
  in
  let test, code =
    if i.kind = "edge" then
      ("Exercise the consumer against the provider. Cover success and a provider failure.",
       "Define the provider contract and connect the consumer. Handle provider failure.")
    else
      ("Test the public behavior and a rejected input.",
       "Define the module interface and implement its responsibility.")
  in
  let risks =
    if i.risks = [] then []
    else "" :: "Perceived risks" :: List.map (fun r -> "- " ^ r) i.risks
  in
  let checks =
    if i.checks = [] then []
    else "" :: "Planned checks" :: List.map (fun c -> "- " ^ c) i.checks
  in
  let detail = String.concat "\n"
    (["Draft · " ^ subject; i.summary; "Base " ^ commit] @ risks @ checks @
     [""; "Test · " ^ i.name; test; "Record the failing case and the result after implementation.";
      ""; "Implementation · " ^ i.name; code; "Run the agreed tests and cite the commit.";
      ""; "Acceptance"; criterion])
  in {i with detail}

let explain i =
  if draft i || section i.id <> "" then String.concat "\n" [i.name; i.summary; i.detail] else
  let source = if i.checks = [] then "BotBoard project map" else "project architecture" in
  let result =
    if i.checks = [] then "Read only."
    else
      Printf.sprintf "Check %s is %s. %s"
        (String.concat ", " i.checks)
        i.status i.detail
  in
  Printf.sprintf "%s — %s %s Source: %s." i.name i.summary result source

let detail action item query =
  match action with
  | "suggestions" -> "Waiting for view advice on " ^ item.name
  | "suggest" -> "Agent suggestion · " ^ query
  | "explain" -> explain item
  | "expand" -> "Showing related items for " ^ item.name
  | _ -> "Selected " ^ item.name
