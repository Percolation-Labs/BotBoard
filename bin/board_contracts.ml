open Board_markup

exception Invalid of string

let reject text = raise (Invalid text)
let object_fields = function `Assoc fields -> fields | _ -> reject "Expected an object"
let text = function `String s -> s | _ -> reject "Expected text"

let strings key row =
  match get key row with
  | `Null -> []
  | `List values -> List.map text values
  | _ -> reject (key ^ " must be a list of strings")

let optional key row = match get key row with `Null -> "" | v -> text v
let unique values = List.sort_uniq String.compare values
let json_strings values = `List (List.map (fun v -> `String v) values)

let validate_node registered (id, raw) =
  let fields = object_fields raw in
  List.iter
    (fun (k, _) ->
      if not (List.mem k [ "summary"; "interfaces"; "uses"; "checks"; "clauses" ]) then
        reject ("Unknown module field: " ^ k))
    fields;
  let files =
    match List.assoc_opt id registered with
    | Some files -> List.map text (list files)
    | None -> reject ("Module is not registered: " ^ id)
  in
  let interfaces = unique (strings "interfaces" raw) in
  let uses = unique (strings "uses" raw) in
  List.iter
    (fun p -> if not (List.mem p files) then reject ("Interface is not owned by " ^ id ^ ": " ^ p))
    interfaces;
  List.iter
    (fun dep -> if not (List.mem_assoc dep registered) then reject ("Unknown dependency: " ^ dep))
    uses;
  ( id,
    `Assoc
      [
        ("id", `String id);
        ("summary", `String (optional "summary" raw));
        ("interfaces", json_strings interfaces);
        ("uses", json_strings uses);
        ("checks", json_strings (strings "checks" raw));
        ("clauses", json_strings (strings "clauses" raw));
        ("declared", `Bool true);
      ] )

let acyclic nodes =
  let by_id = Hashtbl.create 32 in
  let indegree = Hashtbl.create 32 in
  List.iter
    (fun (id, row) ->
      Hashtbl.add by_id id (strings "uses" row);
      Hashtbl.add indegree id 0)
    nodes;
  List.iter
    (fun (_, row) ->
      List.iter
        (fun id -> Hashtbl.replace indegree id (1 + Hashtbl.find indegree id))
        (strings "uses" row))
    nodes;
  let queue = Queue.create () in
  Hashtbl.iter (fun id n -> if n = 0 then Queue.add id queue) indegree;
  let visited = ref 0 in
  while not (Queue.is_empty queue) do
    let id = Queue.take queue in
    incr visited;
    List.iter
      (fun dep ->
        let n = Hashtbl.find indegree dep - 1 in
        Hashtbl.replace indegree dep n;
        if n = 0 then Queue.add dep queue)
      (Hashtbl.find by_id id)
  done;
  if !visited <> List.length nodes then reject "Dependency cycle: surfaces.json must describe a DAG"

let parse project source =
  if String.length source > 1048576 then reject "surfaces.json exceeds the 1 MiB display limit";
  let raw = Yojson.Basic.from_string source in
  let fields = object_fields raw in
  if List.exists (fun (k, _) -> not (List.mem k [ "format"; "modules" ])) fields then
    reject "Unknown surfaces.json field";
  if get "format" raw <> `Int 1 then reject "Expected surfaces.json format 1";
  let registered = object_fields (get "modules" project) in
  let declarations = object_fields (get "modules" raw) in
  if List.length (unique (List.map fst declarations)) <> List.length declarations then
    reject "Duplicate module declaration";
  let declared = List.map (validate_node registered) declarations in
  let nodes =
    List.map
      (fun (id, _) ->
        match List.assoc_opt id declared with
        | Some row -> (id, row)
        | None -> (id, `Assoc [ ("id", `String id); ("declared", `Bool false); ("uses", `List []) ]))
      registered
  in
  acyclic nodes;
  `List (List.map snd nodes)

let enrich ~source project =
  let map, diagnostic =
    match source with
    | None -> (`List [], "No dependency declaration. Add surfaces.json to the registered bundle.")
    | Some source -> (
        try (parse project source, "") with
        | Invalid reason -> (`List [], reason)
        | Yojson.Json_error _ -> (`List [], "surfaces.json is not valid JSON"))
  in
  match project with
  | `Assoc fields -> `Assoc (("surface_map", map) :: ("surface_error", `String diagnostic) :: fields)
  | _ -> project
