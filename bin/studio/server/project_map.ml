open Yojson.Safe.Util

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
}

type edge = {
  id : string;
  source : string;
  target : string;
  name : string;
  summary : string;
  checks : string list;
}

type t = { modules : string list; nodes : node list; edges : edge list; warning : string }

exception Invalid of string
let invalid text = raise (Invalid text)
let field key value = try member key value with _ -> `Null
let string key value = try field key value |> to_string with _ -> invalid ("Invalid " ^ key)
let strings key value = try field key value |> to_list |> List.map to_string with _ -> invalid ("Invalid " ^ key)
let optional_strings key value = if field key value = `Null then [] else strings key value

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
  if List.length values <> List.length (List.sort_uniq String.compare values) then
    invalid ("Duplicate " ^ label)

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
  { id; module_id=id; parent=""; name=(if source = `Null then title id else title id);
    summary; files; interfaces=(if source = `Null then interfaces files else optional_strings "interfaces" source);
    checks=optional_strings "checks" source; clauses=optional_strings "clauses" source }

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
      files=direct; interfaces=interfaces direct; checks=[]; clauses=[] }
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
        summary=name ^ " uses the provider interface."; checks=to_.checks })) modules in
  { modules=List.map fst modules; nodes; edges; warning="" }

let only keys value =
  try List.iter (fun (key, _) -> if not (List.mem key keys) then invalid ("Unknown architecture field " ^ key)) (to_assoc value)
  with Invalid _ as error -> raise error | _ -> invalid "Architecture entry must be an object"

let custom modules doc fallback =
  only ["format";"nodes";"edges"] doc;
  if field "format" doc <> `Int 1 then invalid "Architecture format must be 1";
  let roots = List.map (fun (id, files) ->
    match List.find_opt (fun (node : node) -> node.id = id) fallback.nodes with
    | Some node -> {node with parent=""; files}
    | None -> root_node id files ()) modules in
  let declared = try field "nodes" doc |> to_list with _ -> invalid "Architecture nodes must be an array" in
  let additions = List.map (fun raw ->
    only ["id";"parent";"module";"name";"summary";"files";"interfaces";"checks";"clauses"] raw;
    let id = string "id" raw in
    let parent = try string "parent" raw with _ -> "" in
    let module_id = try string "module" raw with _ -> List.hd (String.split_on_char '/' id) in
    if not (slug id) || not (slug module_id) || not (List.mem_assoc module_id modules) then invalid "Invalid architecture node ID or module";
    if id = module_id && parent <> "" then invalid "Module roots cannot have a parent";
    if id <> module_id && parent = "" then invalid "Nested nodes need a parent";
    let allowed = List.assoc module_id modules in
    let files = optional_strings "files" raw in
    List.iter (fun file -> if not (path file && List.mem file allowed) then invalid ("Unmapped architecture file " ^ file)) files;
    { id; module_id; parent; name=(try string "name" raw with _ -> title id);
      summary=(try string "summary" raw with _ -> ""); files;
      interfaces=optional_strings "interfaces" raw; checks=optional_strings "checks" raw;
      clauses=optional_strings "clauses" raw }) declared in
  unique "node ID" (List.map (fun (node : node) -> node.id) additions);
  unique "child file" (List.concat_map (fun (node : node) ->
    if node.parent = "" then [] else node.files) additions);
  let nodes = List.fold_left (fun nodes (node : node) ->
    if node.id = node.module_id then
      List.map (fun (old : node) -> if old.id = node.id then {node with files=List.assoc node.id modules} else old) nodes
    else nodes @ [node]) roots additions in
  unique "node ID" (List.map (fun (node : node) -> node.id) nodes);
  List.iter (fun (node : node) ->
    if node.parent <> "" && not (List.exists (fun (parent : node) ->
      parent.id = node.parent && parent.module_id = node.module_id) nodes) then
      invalid ("Unknown parent " ^ node.parent)) nodes;
  List.iter (fun (node : node) ->
    let rec walk seen (current : node) =
      if List.mem current.id seen then invalid "Architecture contains a parent cycle";
      match List.find_opt (fun (parent : node) -> parent.id = current.parent) nodes with
      | Some parent when current.parent <> "" -> walk (current.id :: seen) parent
      | _ -> ()
    in walk [] node) nodes;
  let raw_edges = if field "edges" doc = `Null then [] else
    try field "edges" doc |> to_list with _ -> invalid "Architecture edges must be an array" in
  let edges = List.map (fun raw ->
    only ["id";"from";"to";"name";"summary";"checks"] raw;
    let id=string "id" raw and source=string "from" raw and target=string "to" raw in
    if not (slug id) || not (List.exists (fun (n : node) -> n.id=source) nodes)
      || not (List.exists (fun (n : node) -> n.id=target) nodes) then invalid "Architecture edge has an unknown endpoint";
    let name=try string "name" raw with _ -> source ^ " → " ^ target in
    {id;source;target;name;summary=(try string "summary" raw with _ -> name);checks=optional_strings "checks" raw}) raw_edges in
  unique "edge ID" (List.map (fun edge -> edge.id) edges);
  {fallback with nodes; edges}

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
        (try custom modules doc fallback with Invalid warning -> {fallback with warning})
  with Invalid warning -> {modules=[];nodes=[];edges=[];warning}

let read ~git ~commit =
  let open Lwt.Syntax in
  let optional_file path =
    Lwt.catch
      (fun () -> let+ raw=git ["show";commit ^ ":" ^ path] in Some raw)
      (fun _ -> Lwt.return_none)
  in
  let* map = optional_file ".botboard/project.json" in
  match map with
  | None -> Lwt.return {modules=[];nodes=[];edges=[];warning="Commit .botboard/project.json to show the project schematic."}
  | Some map ->
      let* topology = optional_file ".botboard/studio.json" in
      let* legacy = optional_file "surfaces.json" in
      let parse = Option.map (fun raw -> try Yojson.Safe.from_string raw with _ -> `Null) in
      let project = try Yojson.Safe.from_string map with _ -> `Null in
      let parsed_legacy = parse legacy in
      let legacy_warning = match parsed_legacy with
        | Some (`Assoc _) | None -> ""
        | Some _ -> "Invalid surfaces.json; derived schematic shown without legacy connections." in
      let graph = load ~project ~topology:(parse topology)
          ~legacy:(if legacy_warning = "" then parsed_legacy else None) in
      let graph = if legacy_warning = "" || graph.warning <> "" then graph
        else {graph with warning=legacy_warning} in
      Lwt.return graph
