open Yojson.Safe.Util

type check_mode = Archive | Worktree
type check_clock = Push | Trunk | Full

type check_spec = {
  name : string;
  argv : string list;
  cwd : string;
  timeout_seconds : int;
  mode : check_mode;
  clock : check_clock;
  auto : bool;
  kind : string;
  summary : string;
}

let clock_to_string = function Push -> "push" | Trunk -> "trunk" | Full -> "full"

type node = {
  id : string;
  module_id : string;
  parent : string;
  name : string;
  summary : string;
  files : string list;
  interfaces : string list;
  checks : string list;
  clauses : string list;
  risks : string list;
}

type edge = {
  id : string;
  source : string;
  target : string;
  name : string;
  summary : string;
  kind : string;
  checks : string list;
  risks : string list;
}

type t = {
  modules : string list;
  nodes : node list;
  edges : edge list;
  checks : check_spec list;
  warning : string;
}

exception Invalid of string
let invalid text = raise (Invalid text)
let field key value = try member key value with _ -> `Null
let string key value = try field key value |> to_string with _ -> invalid ("Invalid " ^ key)
let strings key value = try field key value |> to_list |> List.map to_string with _ -> invalid ("Invalid " ^ key)
let optional_strings key value = if field key value = `Null then [] else strings key value
let optional_string key fallback value =
  if field key value = `Null then fallback else string key value

let slug value =
  String.length value > 0 && String.length value <= 128
  && value.[0] >= 'a' && value.[0] <= 'z'
  && String.for_all (function 'a'..'z' | '0'..'9' | '-' | '_' | '/' -> true | _ -> false) value

let path value =
  let parts = String.split_on_char '/' value in
  value <> "" && value.[0] <> '/' && not (String.contains value '\\')
  && not (String.contains value '\000')
  && List.for_all (fun part -> part <> "" && part <> "." && part <> "..") parts

let unique label values =
  let seen = Hashtbl.create (List.length values) in
  List.iter (fun value ->
    if Hashtbl.mem seen value then invalid ("Duplicate " ^ label ^ " " ^ value);
    Hashtbl.add seen value ()) values

let module_files project =
  let modules = field "modules" project |> to_assoc in
  if modules = [] then invalid "Project has no mapped modules";
  unique "module" (List.map fst modules);
  let parsed = List.map (fun (id, files) ->
    if not (slug id) || String.contains id '/' then invalid "Invalid module ID";
    let files = try files |> to_list |> List.map to_string with _ -> invalid ("Invalid files for " ^ id) in
    List.iter (fun file -> if not (path file) then invalid ("Invalid mapped path for " ^ id)) files;
    unique "mapped path" files;
    id, files) modules in
  unique "project path" (List.concat_map snd parsed);
  parsed

let title value =
  value |> String.map (function '-' | '_' -> ' ' | c -> c)
  |> String.capitalize_ascii

let interfaces files =
  List.filter (fun file -> Filename.check_suffix file ".mli" || Filename.basename file = "contract.md") files

let legacy_modules legacy =
  match legacy with
  | None -> []
  | Some doc ->
      try field "modules" doc |> to_assoc with _ -> invalid "Invalid surfaces.json modules"

let root_node id files ?legacy () =
  let source = Option.value ~default:`Null legacy in
  let summary = if source = `Null then Printf.sprintf "%d mapped files" (List.length files)
    else Option.value (try Some (string "summary" source) with _ -> None)
      ~default:(Printf.sprintf "%d mapped files" (List.length files)) in
  { id; module_id=id; parent=""; name=title id;
    summary; files; interfaces=(if source = `Null then interfaces files else optional_strings "interfaces" source);
    checks=optional_strings "checks" source; clauses=optional_strings "clauses" source; risks=[] }

let directory_parts file =
  let parts = String.split_on_char '/' file in
  let rec build current = function
    | [] | [_] -> []
    | part :: rest ->
        let current = if current = "" then part else current ^ "/" ^ part in
        current :: build current rest
  in build "" parts

let module_tree id files ?legacy () =
  let legacy = Option.bind legacy (fun doc -> List.assoc_opt id (legacy_modules doc)) in
  let root = root_node id files ?legacy () in
  let dirs = files |> List.concat_map directory_parts |> List.sort_uniq String.compare in
  let folder dir =
    let parent_dir = Filename.dirname dir in
    let parent = if parent_dir = "." then id else id ^ "/" ^ parent_dir in
    let direct = List.filter (fun file -> Filename.dirname file = dir) files in
    let children = List.length (List.filter (fun other -> Filename.dirname other = dir) dirs) in
    { id=id ^ "/" ^ dir; module_id=id; parent; name=title (Filename.basename dir);
      summary=Printf.sprintf "%d files · %d folders" (List.length direct) children;
      files=direct; interfaces=interfaces direct; checks=[]; clauses=[]; risks=[] }
  in
  root :: List.map folder dirs

let basic modules legacy =
  let nodes = List.concat_map (fun (id, files) ->
    module_tree id files ~legacy ()) modules in
  let edges = List.concat_map (fun (id, _) ->
    let source = Option.value ~default:`Null (List.assoc_opt id (legacy_modules legacy)) in
    (if source = `Null then [] else optional_strings "uses" source)
    |> List.map (fun target ->
      if not (List.mem_assoc target modules) then invalid ("Unknown surface dependency " ^ target);
      let from = Option.get (List.find_opt (fun (node : node) -> node.id = id) nodes) in
      let to_ = Option.get (List.find_opt (fun (node : node) -> node.id = target) nodes) in
      let name = from.name ^ " → " ^ to_.name in
      { id=id ^ ":" ^ target; source=id; target; name;
        summary=name ^ " uses the provider interface."; kind=""; checks=to_.checks; risks=[] })) modules in
  { modules=List.map fst modules; nodes; edges; checks=[]; warning="" }

let only keys value =
  try List.iter (fun (key, _) -> if not (List.mem key keys) then invalid ("Unknown architecture field " ^ key)) (to_assoc value)
  with Invalid _ as error -> raise error | _ -> invalid "Architecture entry must be an object"

let optional_risks raw =
  let items = optional_strings "risks" raw |> List.map String.trim in
  List.iter (fun r ->
    if r = "" || String.length r > 256 || String.contains r '\000'
       || not (String.is_valid_utf_8 r) then
      invalid "Invalid risk entry") items;
  items

let parse_node modules raw =
  let id = string "id" raw in
  try
    only ["id";"parent";"module";"name";"summary";"files";"interfaces";"checks";"clauses";"risks"] raw;
    let parent = optional_string "parent" "" raw in
    let module_id = optional_string "module" (List.hd (String.split_on_char '/' id)) raw in
    if not (slug id) || not (slug module_id) || not (List.mem_assoc module_id modules) then invalid "Invalid architecture node ID or module";
    if id = module_id && parent <> "" then invalid "Module roots cannot have a parent";
    if id <> module_id && parent = "" then invalid "Nested nodes need a parent";
    let allowed = List.assoc module_id modules in
    let files = optional_strings "files" raw in
    List.iter (fun file -> if not (path file && List.mem file allowed) then
      invalid (Printf.sprintf "file %S is not mapped to module %S" file module_id)) files;
    { id; module_id; parent; name=optional_string "name" (title id) raw;
      summary=optional_string "summary" "" raw; files;
      interfaces=optional_strings "interfaces" raw; checks=optional_strings "checks" raw;
      clauses=optional_strings "clauses" raw; risks=optional_risks raw }
  with Invalid message -> invalid ("Node " ^ id ^ ": " ^ message)

let validate_parents nodes =
  List.iter (fun (node : node) ->
    if node.parent <> "" && not (List.exists (fun (parent : node) ->
      parent.id = node.parent && parent.module_id = node.module_id) nodes) then
      invalid (Printf.sprintf "Node %s: parent %S must exist in module %S"
        node.id node.parent node.module_id)) nodes;
  List.iter (fun (node : node) ->
    let rec walk seen (current : node) =
      if List.mem current.id seen then
        invalid ("Parent cycle: " ^ String.concat " -> " (List.rev (current.id :: seen)));
      match List.find_opt (fun (parent : node) -> parent.id = current.parent) nodes with
      | Some parent when current.parent <> "" -> walk (current.id :: seen) parent
      | _ -> ()
    in walk [] node) nodes

let parse_edge nodes raw =
  let id = string "id" raw in
  try
    only ["id";"from";"to";"name";"summary";"kind";"checks";"risks"] raw;
    if not (slug id) then invalid "Invalid edge ID";
    let source=string "from" raw and target=string "to" raw in
    List.iter (fun endpoint ->
      if not (List.exists (fun (n : node) -> n.id=endpoint) nodes) then
        invalid (Printf.sprintf "unknown endpoint %S" endpoint)) [source; target];
    let name=optional_string "name" (source ^ " → " ^ target) raw in
    let kind=optional_string "kind" "" raw in
    if not (List.mem kind ["";"sync";"async";"ui";"aspect";"data"]) then
      invalid "kind must be sync, async, ui, aspect or data";
    {id;source;target;name;summary=optional_string "summary" name raw;kind;
     checks=optional_strings "checks" raw; risks=optional_risks raw}
  with Invalid message -> invalid ("Edge " ^ id ^ ": " ^ message)

let parse_argv raw =
  let argv = try raw |> to_list |> List.map to_string with _ -> invalid "argv must be a string array" in
  match argv with
  | [] -> invalid "argv must not be empty"
  | prog :: _ when String.trim prog = "" -> invalid "argv[0] must not be empty"
  | _ ->
      List.iter (fun arg ->
        if String.contains arg '\000' then invalid "argv must not contain NUL bytes") argv;
      argv

let parse_check (name, raw) =
  try
    if not (slug name) then invalid "Invalid check name";
    match raw with
    | `List _ ->
        { name; argv=parse_argv raw; cwd=""; timeout_seconds=120; mode=Archive;
          clock=Push; auto=true; kind=""; summary="" }
    | `Assoc _ ->
        only ["argv";"cwd";"timeout_seconds";"mode";"clock";"auto";"kind";"summary"] raw;
        let argv = parse_argv (field "argv" raw) in
        let cwd = optional_string "cwd" "" raw in
        if cwd <> "" && cwd <> "." && not (path cwd) then invalid "Invalid cwd";
        let timeout_seconds =
          match field "timeout_seconds" raw with
          | `Null -> 120
          | `Int n when n >= 1 && n <= 600 -> n
          | _ -> invalid "timeout_seconds must be an integer between 1 and 600"
        in
        let mode =
          match optional_string "mode" "archive" raw with
          | "archive" -> Archive
          | "worktree" -> Worktree
          | _ -> invalid "mode must be archive or worktree"
        in
        let clock =
          match optional_string "clock" "push" raw with
          | "push" -> Push
          | "trunk" -> Trunk
          | "full" -> Full
          | _ -> invalid "clock must be push, trunk or full"
        in
        let auto =
          match field "auto" raw with
          | `Null -> clock = Push
          | `Bool value -> value
          | _ -> invalid "auto must be a boolean"
        in
        let kind = optional_string "kind" "" raw in
        if not (List.mem kind ["";"contract";"relation";"ui";"integration";"promise";"mutation"]) then
          invalid "kind must be contract, relation, ui, integration, promise or mutation";
        let summary = optional_string "summary" "" raw |> String.trim in
        if String.length summary > 256 || String.contains summary '\000'
           || not (String.is_valid_utf_8 summary) then
          invalid "Invalid summary";
        { name; argv; cwd; timeout_seconds; mode; clock; auto; kind; summary }
    | _ -> invalid "Check definition must be an argv array or object"
  with Invalid message -> invalid ("Check " ^ name ^ ": " ^ message)

let parse_checks doc =
  match field "checks" doc with
  | `Null -> []
  | raw ->
      let entries = try to_assoc raw with _ -> invalid "Architecture checks must be an object" in
      unique "check name" (List.map fst entries);
      List.map parse_check entries

let custom modules doc fallback =
  only ["format";"nodes";"edges";"checks"] doc;
  if field "format" doc <> `Int 1 then invalid "Architecture format must be 1";
  let roots = List.map (fun (id, files) ->
    match List.find_opt (fun (node : node) -> node.id = id) fallback.nodes with
    | Some node -> {node with parent=""; files}
    | None -> root_node id files ()) modules in
  let declared = try field "nodes" doc |> to_list with _ -> invalid "Architecture nodes must be an array" in
  let additions = List.map (parse_node modules) declared in
  unique "node ID" (List.map (fun (node : node) -> node.id) additions);
  let nodes = List.fold_left (fun nodes (node : node) ->
    if node.id = node.module_id then
      List.map (fun (old : node) -> if old.id = node.id then {node with files=List.assoc node.id modules} else old) nodes
    else nodes @ [node]) roots additions in
  unique "node ID" (List.map (fun (node : node) -> node.id) nodes);
  validate_parents nodes;
  let raw_edges = if field "edges" doc = `Null then [] else
    try field "edges" doc |> to_list with _ -> invalid "Architecture edges must be an array" in
  let edges = List.map (parse_edge nodes) raw_edges in
  unique "edge ID" (List.map (fun edge -> edge.id) edges);
  let checks = parse_checks doc in
  {fallback with nodes; edges; checks}

let load ~project ~topology ~legacy =
  try
    let modules = module_files project in
    let fallback =
      try basic modules legacy
      with Invalid warning ->
        { (basic modules None) with warning = warning } in
    match topology with
    | None -> fallback
    | Some doc ->
        (try custom modules doc fallback with Invalid message ->
          {fallback with warning="Schematic rejected: " ^ message ^
            ". Derived folders shown; custom relationships were not loaded."})
  with Invalid warning | Type_error (warning, _) -> {modules=[];nodes=[];edges=[];checks=[];warning}

let validate ~project ~topology =
  try
    let modules = module_files project in
    ignore (custom modules topology (basic modules None));
    Ok ()
  with Invalid message | Type_error (message, _) -> Error message
