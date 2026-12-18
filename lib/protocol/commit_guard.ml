open Domain

type change = { status : string; paths : string list }

type reason =
  | Held of { module_name : string; card : string; attempt : string }
  | Not_held of { module_name : string; holder : string option }
  | Unmapped

type checked = { path : string; status : string; reason : reason }

let live (card : card) =
  match (card.status, card.holding) with
  | (Doing | Waiting), Some h -> Some h
  | _ -> None

let holder (state : t) project (r : resource) =
  List.find_map
    (fun (c : card) ->
      if c.project <> project || c.id <> r.card then None
      else match live c with Some h when h.attempt = r.attempt -> Some (c, h) | _ -> None)
    state.cards

let file_holder (state : t) project path =
  List.find_map
    (fun (r : resource) ->
      if r.project = project && r.kind = File && r.name = path then holder state project r
      else None)
    state.resources

let owner (p : project) path =
  List.find_map (fun (name, files) -> if List.mem path files then Some name else None) p.modules

let classify state (p : project) agent status path =
  let reason =
    match (owner p path, file_holder state p.id path) with
    | Some module_name, Some ((c : card), (h : holding)) when h.agent = agent ->
        Held { module_name; card = c.id; attempt = h.attempt }
    | Some module_name, held ->
        Not_held { module_name; holder = Option.map (fun (_, (h : holding)) -> h.agent) held }
    | None, _ -> Unmapped
  in
  { path; status; reason }

let decide (state : t) ~project ~agent changes =
  let p =
    match List.find_opt (fun (p : project) -> p.id = project) state.projects with
    | Some p -> p
    | None -> Fault.invalid "Unknown project"
  in
  if not (List.exists (fun (a : agent) -> a.project = project && a.id = agent) state.agents) then
    Fault.invalid "Unknown agent";
  let checked =
    List.concat_map
      (fun (c : change) -> List.map (classify state p agent c.status) c.paths)
      changes
  in
  match List.filter (fun c -> match c.reason with Held _ -> false | _ -> true) checked with
  | [] -> Ok checked
  | refused -> Error refused
