open Lwt.Syntax
open Catalog
open Yojson.Safe.Util

type t = {
  project : string;
  lock : Lwt_mutex.t;
  mutable reader : Yojson.Safe.t option;
  mutable revision : int;
  mutable commit : string;
  mutable sources : item list;
  mutable items : item list;
  mutable view : Focus.view;
  mutable mode : string;
  mutable arrangement : string;
  mutable scope : string;
  mutable scope_history : string list;
  mutable modules : string list;
  mutable check_specs : (string * Project_map.check_spec) list;
  mutable map_warning : string;
  mutable message : string;
  mutable history : Focus.view list;
  mutable running : string option;
  mutable outcomes : (string * (string * string)) list;
  mutable check_results : (string * (string * string)) list;
  mutable check_durations : (string * int) list;
  mutable cache_loaded : bool;
  mutable replies : (string * (string * string)) list;
  mutable reviews : (string * item) list;
}

exception Reject of int * string

let reject code reason = raise (Reject (code, reason))

let stale () =
  reject 409 "Selection changed. Read the current view before retrying."

let create ?(project = "p001") () =
  {
    project;
    lock = Lwt_mutex.create ();
    reader = None;
    revision = int_of_float (Unix.gettimeofday () *. 1000.);
    commit = "";
    sources = [];
    items = [];
    view = Focus.initial;
    mode = "context";
    arrangement = "grid";
    scope = "";
    scope_history = [];
    modules = [];
    check_specs = [];
    map_warning = "";
    message = "Choose a module or a crossing.";
    history = [];
    running = None;
    outcomes = [];
    check_results = [];
    check_durations = [];
    cache_loaded = false;
    replies = [];
    reviews = [];
  }

let snapshot s =
  let checks =
    Catalog.check_catalog ~durations:s.check_durations ~specs:s.check_specs
      ~items:s.items s.check_results
  in
  Catalog.snapshot ~reader:s.reader ~revision:s.revision ~commit:s.commit
    ~project:s.project ~scope:s.scope ~modules:s.modules
    ~map_warning:s.map_warning ~items:s.items ~checks ~view:s.view ~mode:s.mode
    ~message:s.message ~arrangement:s.arrangement

let cache_path = ".studio-cache.json"
let cache_tmp = ".studio-cache.json.tmp"

let is_terminal_status = function
  | "passed" | "failed" | "unrecorded" -> true
  | _ -> false

let load_cache commit =
  if commit = "" then ([], [])
  else
    match Studio_safe.Fs.read_regular_capped cache_path with
    | None -> ([], [])
    | Some raw -> (
        try
          let doc = Yojson.Safe.from_string raw in
          match (member "commit" doc, member "checks" doc) with
          | `String sha, `Assoc entries when sha = commit ->
              List.fold_left
                (fun (outcomes, durations) (name, entry) ->
                  if name = "" then (outcomes, durations)
                  else
                    match entry with
                    | `Assoc _ -> (
                        match member "status" entry |> to_string_option with
                        | Some status when is_terminal_status status ->
                            let detail =
                              member "detail" entry |> to_string_option
                              |> Option.value ~default:""
                            in
                            let durations =
                              match member "durationMs" entry with
                              | `Int ms when ms >= 0 -> (name, ms) :: durations
                              | _ -> durations
                            in
                            ((name, (status, detail)) :: outcomes, durations)
                        | _ -> (outcomes, durations))
                    | _ -> (outcomes, durations))
                ([], []) entries
              |> fun (outcomes, durations) ->
              (List.rev outcomes, List.rev durations)
          | _ -> ([], [])
        with _ -> ([], []))

let save_cache s =
  if s.commit <> "" then
    try
      let seen = Hashtbl.create 16 in
      let entries =
        s.outcomes
        |> List.filter_map (fun (name, (status, detail)) ->
               if
                 name = "" || Hashtbl.mem seen name
                 || not (is_terminal_status status)
               then None
               else (
                 Hashtbl.add seen name ();
                 let base =
                   [ ("status", `String status); ("detail", `String detail) ]
                 in
                 let fields =
                   match List.assoc_opt name s.check_durations with
                   | Some ms when ms >= 0 -> base @ [ ("durationMs", `Int ms) ]
                   | _ -> base
                 in
                 Some (name, `Assoc fields)))
      in
      let payload =
        Yojson.Safe.to_string
          (`Assoc [ ("commit", `String s.commit); ("checks", `Assoc entries) ])
      in
      (try Unix.unlink cache_tmp with _ -> ());
      let fd =
        Unix.openfile cache_tmp
          [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL ]
          0o600
      in
      let write_all fd buf =
        let len = String.length buf in
        let rec loop off =
          if off < len then
            let n = Unix.write_substring fd buf off (len - off) in
            loop (off + n)
        in
        loop 0
      in
      try
        Fun.protect
          ~finally:(fun () -> try Unix.close fd with _ -> ())
          (fun () ->
            Unix.fchmod fd 0o600;
            write_all fd payload);
        Unix.rename cache_tmp cache_path
      with exn ->
        (try Unix.unlink cache_tmp with _ -> ());
        raise exn
    with _ -> ()

let publish s message =
  s.revision <- s.revision + 1;
  s.message <- message;
  Events.notify ()

let git args = Lwt.map String.trim (Repository.git args)
let reset s commit =
  if not (reserved (String.lowercase_ascii s.view.query)) then (
    s.reader <- None; s.view <- Focus.initial; s.mode <- "context")
  else s.view <- {s.view with pending=""};
  s.history <- [];
  s.scope <- "";
  s.scope_history <- [];
  s.outcomes <- [];
  s.check_results <- [];
  s.check_durations <- [];
  s.cache_loaded <- false;
  s.commit <- commit;
  s.replies <- []

let matches items query = search items query |> List.map (fun i -> i.id)
let refresh_locked s =
  let* commit = git [ "rev-parse"; "HEAD" ] in
  let* graph = Repository.project_map ~git ~commit in
  let* board = Runner.read s.project in
  let state = member "state" board in
  let* events = Activity.recent s.project (str "board_commit" board) in
  let* records =
    if commit = s.commit then Lwt.return s.sources
    else if graph.modules = [] then Lwt.return []
    else Repository.history commit
  in
  s.sources <- records;
  let work = Activity.annotate (Activity.combine events records) (work s.project state) in
  let linked = List.map (fun i ->
    if find work i.parent = None then {i with parent=""} else i) records in
  let surfaces, warning = architecture graph in
  s.modules <- graph.modules;
  s.check_specs <-
    List.map (fun (spec : Project_map.check_spec) -> (spec.name, spec)) graph.checks;
  s.map_warning <- warning;
  let items = surfaces @ holdings s.project state @ work @ linked in
  let changed = commit <> s.commit in
  if changed then reset s commit;
  let from_board = evidence s.project state commit in
  if not s.cache_loaded && s.commit <> "" && s.check_results = [] && s.outcomes = [] then (
    s.cache_loaded <- true;
    let cached_outcomes, cached_durations = load_cache s.commit in
    let cached_only =
      List.filter
        (fun (key, _) -> List.assoc_opt key from_board = None)
        cached_outcomes
    in
    let usable_durations =
      List.filter
        (fun (key, _) ->
          match (List.assoc_opt key from_board, List.assoc_opt key cached_outcomes) with
          | None, _ -> true
          | Some (board_status, _), Some (cached_status, _) ->
              board_status = cached_status
          | Some _, None -> false)
        cached_durations
    in
    if cached_only <> [] then s.outcomes <- cached_only;
    if usable_durations <> [] then s.check_durations <- usable_durations);
  let keep_local =
    List.filter
      (fun (key, (status, _)) ->
        status = "running" || status = "unrecorded"
        ||
        match List.assoc_opt key from_board with
        | None -> true
        | Some (board_status, _) -> board_status = status)
      s.outcomes
  in
  let all = keep_local @ from_board in
  s.check_results <- all;
  let drafts = if changed then [] else List.filter draft s.items in
  let next =
    List.map (project ~specs:s.check_specs all) items
    @ List.map snd s.reviews @ drafts
  in
  if changed || next <> s.items then (
    s.items <- next;
    if s.view.query <> "" then
      s.view <- {s.view with results = matches next s.view.query};
    if s.view.selected <> "" && find next s.view.selected = None then (
      s.view <- Focus.initial;
      s.mode <- "context");
    publish s (if changed && s.view.query = "" then "Choose a module or crossing." else s.message));
  Lwt.return_unit

let refresh s = Lwt_mutex.with_lock s.lock (fun () -> refresh_locked s)

let update s key result =
  s.outcomes <- (key, result) :: List.remove_assoc key s.outcomes;
  s.check_results <- (key, result) :: List.remove_assoc key s.check_results;
  s.items <- List.map (project ~specs:s.check_specs s.check_results) s.items

let clock_rank s name =
  match List.assoc_opt name s.check_specs with
  | Some { Project_map.clock = Push; _ } | None -> 0
  | Some { Project_map.clock = Trunk; _ } -> 1
  | Some { Project_map.clock = Full; _ } -> 2

let check_clock s name =
  match List.assoc_opt name s.check_specs with
  | Some (spec : Project_map.check_spec) -> spec.clock
  | None -> Project_map.Push

let is_auto_check s name =
  match List.assoc_opt name s.check_specs with
  | Some (spec : Project_map.check_spec) -> spec.auto
  | None -> true

let order_checks s names =
  let seen = Hashtbl.create 16 in
  let unique =
    List.filter
      (fun name ->
        if Hashtbl.mem seen name then false
        else (
          Hashtbl.add seen name ();
          true))
      names
  in
  List.stable_sort (fun a b -> compare (clock_rank s a) (clock_rank s b)) unique

let subtree_nodes items root_id =
  let seen = Hashtbl.create 32 in
  let rec walk id =
    if not (Hashtbl.mem seen id) then (
      Hashtbl.add seen id ();
      List.iter
        (fun (item : item) ->
          if item.kind = "node" && item.parent = id then walk item.id)
        items)
  in
  walk root_id;
  seen

let boundary_checks s node_id =
  let nodes = subtree_nodes s.items node_id in
  let checks =
    s.items
    |> List.concat_map (fun (item : item) ->
           if item.kind = "node" && Hashtbl.mem nodes item.id then item.checks
           else if
             item.kind = "edge"
             && (Hashtbl.mem nodes item.src || Hashtbl.mem nodes item.dst)
           then item.checks
           else [])
  in
  order_checks s checks

let to_runner_command (spec : Project_map.check_spec) : Runner.command =
  {
    Runner.argv = spec.argv;
    cwd = spec.cwd;
    timeout_seconds = spec.timeout_seconds;
    mode =
      (match spec.mode with
      | Project_map.Archive -> Runner.Archive
      | Project_map.Worktree -> Runner.Worktree);
  }

let run s checks =
  let commit = s.commit in
  let specs = s.check_specs in
  s.running <- Some (List.hd checks);
  List.iter
    (fun check ->
      s.check_durations <- List.remove_assoc check s.check_durations;
      update s check ("running", "Checking committed source…"))
    checks;
  Lwt.async (fun () ->
      let rec step = function
        | [] -> Lwt.return_unit
        | check :: rest ->
            let command =
              List.assoc_opt check specs |> Option.map to_runner_command
            in
            let started = Unix.gettimeofday () in
            let* status, detail, duration_ms =
              Lwt.catch
                (fun () ->
                  match command with
                  | Some command ->
                      let on_output live =
                        if commit = s.commit then (
                          let live_detail =
                            if live = "" then "Running…"
                            else "Running…\n" ^ live
                          in
                          update s check ("running", live_detail);
                          Events.notify ())
                      in
                      let+ (out : Runner.outcome) =
                        Runner.run_command ~on_output ~command ~project:s.project
                          ~commit ~check ()
                      in
                      (out.status, out.detail, Some (max 0 out.duration_ms))
                  | None ->
                      let+ status, detail =
                        Runner.run ~project:s.project ~commit ~check
                      in
                      let ms =
                        int_of_float
                          ((Unix.gettimeofday () -. started) *. 1000.)
                      in
                      (status, detail, Some (max 0 ms)))
                (fun _ -> Lwt.return ("unrecorded", "Runner interrupted.", None))
            in
            let* () =
              Lwt_mutex.with_lock s.lock (fun () ->
                  if commit = s.commit then (
                    (match duration_ms with
                    | Some ms ->
                        s.check_durations <-
                          (check, ms)
                          :: List.remove_assoc check s.check_durations
                    | None -> ());
                    update s check (status, detail);
                    save_cache s;
                    let headline =
                      match String.split_on_char '\n' detail with
                      | line :: _ when String.trim line <> "" -> line
                      | _ -> check ^ " " ^ status
                    in
                    publish s
                      (if s.mode = "run_here" then headline else s.message));
                  Lwt.return_unit)
            in
            step rest
      in
      let* () = step checks in
      Lwt_mutex.with_lock s.lock (fun () ->
          s.running <- None;
          Lwt.catch (fun () -> refresh_locked s) (fun _ -> Lwt.return_unit)))

let detail s action (i : item) query =
  match action with
  | "run_here" -> (
      if s.running <> None then reject 409 "A check is already running.";
      let selected =
        match String.trim query with
        | "" -> (
            match i.checks with
            | [] -> reject 400 "No approved check for this selection."
            | names ->
                let autos = List.filter (is_auto_check s) names in
                order_checks s (if autos <> [] then autos else names))
        | "auto" -> (
            match i.checks with
            | [] -> reject 400 "No approved check for this selection."
            | names -> (
                match List.filter (is_auto_check s) names with
                | [] ->
                    reject 400
                      "No automatic checks on this selection. Run a specific \
                       check or all layers."
                | autos -> order_checks s autos))
        | "all" -> (
            match i.checks with
            | [] -> reject 400 "No approved check for this selection."
            | names -> order_checks s names)
        | "clock:push" | "clock:trunk" | "clock:full" as scope -> (
            let target_clock =
              match scope with
              | "clock:push" -> Project_map.Push
              | "clock:trunk" -> Project_map.Trunk
              | _ -> Project_map.Full
            in
            let matched =
              List.filter (fun name -> check_clock s name = target_clock) i.checks
            in
            if matched = [] then
              reject 400 ("No checks at " ^ scope ^ " on this selection.")
            else order_checks s matched)
        | "boundaries" ->
            if i.kind <> "node" then
              reject 400 "Boundary exercise requires a module or subsystem node.";
            let all = boundary_checks s i.id in
            let autos = List.filter (is_auto_check s) all in
            if all = [] then
              reject 400 "No boundary checks declared for this surface."
            else if autos = [] then
              reject 400
                "Only manual checks are declared on these boundaries. Use \
                 boundaries:all to run them."
            else autos
        | "boundaries:all" ->
            if i.kind <> "node" then
              reject 400 "Boundary exercise requires a module or subsystem node.";
            let all = boundary_checks s i.id in
            if all = [] then
              reject 400 "No boundary checks declared for this surface."
            else all
        | wanted ->
            let allowed =
              List.mem wanted i.checks
              || (i.kind = "node" && List.mem wanted (boundary_checks s i.id))
            in
            if allowed then [ wanted ]
            else
              reject 400
                ("Check " ^ wanted ^ " is not declared on this selection.")
      in
      run s selected;
      "Running " ^ String.concat ", " selected ^ " on "
      ^ String.sub s.commit 0 (min 8 (String.length s.commit)))
  | _ -> Catalog.detail action i query

let text body key limit =
  match member key body with
  | `Null -> ""
  | `String value when String.length value <= limit -> String.trim value
  | _ -> reject 400 ("Invalid " ^ key)

let parse action body =
  match Catalog.request_key action body with
  | Ok key -> key
  | Error reason -> reject 400 reason

let back s =
  let view, scope, scope_history, history = Catalog.back ~scope:s.scope
      ~scope_history:s.scope_history ~history:s.history ~items:s.items in
  s.scope <- scope; s.scope_history <- scope_history; s.history <- history; view

let navigate s action body revision target query =
  let layout = text body "layout" 16 in
  let hit = find s.items target in
  let hits = search s.items query |> List.map (fun i -> i.id) in
  let scope = Catalog.requested_scope s.scope s.items action target hit in
  let next =
    if action = "back" then back s
    else if Option.is_some scope then
      { Focus.initial with selected=(if target = "" then "" else target) }
    else
      match
        Focus.apply s.view ~current:s.revision ~revision ~action ~target ~query
          ~layout ~known:(Option.is_some hit) ~hits
      with
      | Ok v -> v
      | Error Focus.Stale -> stale ()
      | Error (Focus.Invalid reason) -> reject 400 reason
  in
  let next =
    match action with
    | "search" when reserved (String.lowercase_ascii query) -> {next with selected=""}
    | "show" | "context" when section target <> "" ->
        let query = section target in
        {next with layout="list"; query; results=matches s.items query}
    | _ -> next
  in
  let message =
    match (action, hit) with
    | "back", _ -> "Restored previous view."
    | _, Some i when action = "expand" && not (Catalog.has_children s.items target) -> "No nested components for " ^ i.name ^ "."
    | "expand", Some i -> "Opened " ^ i.name ^ "."
    | "search", _ -> Printf.sprintf "%d matches for %s" (List.length hits) query
    | _, Some i -> detail s action i query
    | _ -> "Project overview"
  in
  if List.mem action [ "show"; "search"; "context"; "expand" ] then
    s.history <- List.take 50 (s.view :: s.history);
  (match scope with
   | Some "" -> s.scope <- ""; s.scope_history <- []
   | Some next when next <> s.scope -> s.scope_history <- s.scope :: s.scope_history; s.scope <- next
   | _ -> ());
  s.mode <-
    (if action = "back" && next.layout = "list" && next.query <> "" then
       "search"
     else action);
  s.view <- next;
  publish s message

let node s id =
  match find s.items id with
  | Some i when i.kind = "node" -> i
  | _ -> reject 400 "Choose a module."

let valid_slug s =
  let valid = function 'a'..'z' | '0'..'9' | '-' -> true | _ -> false in
  s <> "" && s.[0] >= 'a' && s.[0] <= 'z' && String.for_all valid s

let valid_check_slug s =
  let len = String.length s in
  let valid = function 'a'..'z' | '0'..'9' | '_' | '-' -> true | _ -> false in
  len >= 1 && len <= 64 && s.[0] >= 'a' && s.[0] <= 'z' && String.for_all valid s

let valid_edge_kinds = [ ""; "sync"; "async"; "ui"; "aspect"; "data" ]

let split_edge_query query =
  let len = String.length query in
  let rec find pos =
    if pos + 2 > len then None
    else if query.[pos] = ':' && query.[pos + 1] = ':' then Some pos
    else find (pos + 1)
  in
  match find 0 with
  | None -> (String.trim query, "")
  | Some pos ->
      let dest = String.sub query 0 pos |> String.trim in
      let kind = String.sub query (pos + 2) (len - pos - 2) |> String.trim in
      (dest, kind)

let proposed s action target query =
  if query = "" then reject 400 "Supply a responsibility or destination.";
  if List.length (List.filter draft s.items) >= 32 then reject 400 "Draft limit reached.";
  if action = "draft_node" then (
    if target = "" || String.length target > 64 then
      reject 400 "Use a lowercase module ID starting with a letter (or parent/child, up to 64 chars).";
    match String.split_on_char '/' target with
    | [ slug ] ->
        if not (valid_slug slug) then
          reject 400 "Use a lowercase module ID starting with a letter.";
        let id = "draft/" ^ slug in
        if find s.items slug <> None || find s.items id <> None then
          reject 400 "Module already exists.";
        make "node" id (title slug) query
    | [ parent_slug; child_slug ] ->
        if not (valid_slug parent_slug) || not (valid_slug child_slug) then
          reject 400 "Use a lowercase parent/child module ID starting with a letter.";
        let parent_node =
          match find s.items parent_slug with
          | Some p when p.kind = "node" -> p
          | _ -> (
              match find s.items ("draft/" ^ parent_slug) with
              | Some p when p.kind = "node" -> p
              | _ ->
                  reject 400
                    ("Parent module " ^ parent_slug ^ " does not exist."))
        in
        let id = "draft/" ^ target in
        if find s.items target <> None || find s.items id <> None then
          reject 400 "Module already exists.";
        make ~parent:parent_node.id ~module_id:parent_node.module_id "node" id
          (title child_slug) query
    | _ ->
        reject 400 "Use a lowercase module ID or parent/child slug.")
  else (
    let dest_id, raw_kind = split_edge_query query in
    if not (List.mem raw_kind valid_edge_kinds) then
      reject 400 "Crossing kind must be sync, async, ui, aspect, or data.";
    let src = node s target and dst = node s dest_id in
    if target = dest_id || List.exists (fun i -> i.src = target && i.dst = dest_id) s.items
    then reject 400 "Choose a different, unconnected destination.";
    let summary =
      if raw_kind = "" then src.name ^ " would use " ^ dst.name ^ "."
      else
        Printf.sprintf "%s would use %s (%s crossing)." src.name dst.name
          raw_kind
    in
    make ~src:target ~dst:dest_id ~edge_kind:raw_kind "edge"
      ("draft/" ^ target ^ ":" ^ dest_id)
      (src.name ^ " → " ^ dst.name) summary)

let existing_acceptance detail =
  let marker = "\nAcceptance\n" in
  let mlen = String.length marker and dlen = String.length detail in
  let rec find pos =
    if pos + mlen > dlen then ""
    else if String.sub detail pos mlen = marker then
      String.sub detail (pos + mlen) (dlen - pos - mlen)
    else find (pos + 1)
  in
  find 0

let edit s action target query =
  if action <> "draft_node" && (target = "" || target <> s.view.selected) then stale ();
  let selected, items, notice =
    match action with
    | "draft_node" | "draft_edge" ->
        let i = proposed s action target query in
        let msg =
          if action = "draft_edge" && i.edge_kind <> "" then
            Printf.sprintf "Proposed %s crossing %s." i.edge_kind i.name
          else "Proposal updated."
        in
        (i.id, s.items @ [brief s.commit i ""], msg)
    | _ ->
        let i = match find s.items target with
          | Some i when draft i -> i
          | _ -> reject 400 "Choose a proposed change." in
        if action = "draft_note" then (
          if query = "" then reject 400 "Specify acceptance.";
          (target, List.map (fun x -> if x.id = target then brief s.commit i query else x) s.items, "Proposal updated."))
        else if action = "draft_risk" then (
          if query = "" || String.length query > 256 || String.contains query '\000'
             || not (String.is_valid_utf_8 query) then
            reject 400 "Specify a boundary risk (up to 256 bytes).";
          let risks =
            if List.mem query i.risks then i.risks
            else if List.length i.risks >= 16 then reject 400 "Risk limit reached for this draft."
            else i.risks @ [ query ]
          in
          let updated = brief s.commit { i with risks } (existing_acceptance i.detail) in
          (target, List.map (fun x -> if x.id = target then updated else x) s.items, "Draft risk recorded."))
        else if action = "draft_check" then (
          if i.kind <> "node" && i.kind <> "edge" then
            reject 400 "Choose a proposed node or crossing.";
          if not (valid_check_slug query) then
            reject 400 "Use a lowercase check slug starting with a letter (up to 64 chars).";
          let checks =
            if List.mem query i.checks then i.checks
            else if List.length i.checks >= 16 then
              reject 400 "Planned check limit reached for this draft."
            else i.checks @ [ query ]
          in
          let updated = brief s.commit { i with checks } (existing_acceptance i.detail) in
          (target,
           List.map (fun x -> if x.id = target then updated else x) s.items,
           "Attached planned check " ^ query ^ " to " ^ target ^ "."))
        else (
          if List.exists (fun x -> x.src = target || x.dst = target) s.items then
            reject 400 "Remove the proposed connections first.";
          if List.exists (fun x -> x.parent = target) s.items then
            reject 400 "Remove the nested proposed nodes first.";
          ("", List.filter (fun x -> x.id <> target) s.items, "Draft removed."))
  in
  s.items <- items;
  s.view <- { Focus.initial with selected };
  s.mode <- action;
  publish s notice

let command s action body =
  let revision = member "revision" body |> to_int in
  if revision <> s.revision then stale ();
  let target = text body "target" 256 and query = text body "query" 1024 in
  match action with
  | "files" | "source" | "diff" | "historical" ->
      let+ reader = Repository.read s.sources s.commit action target query (text body "base" 40) in
      if revision <> s.revision then stale ();
      s.reader <- Some reader;
      publish s "Reviewing committed source."
  | "close_reader" | "back" when s.reader <> None ->
      s.reader <- None;
      publish s "Returned to selection.";
      Lwt.return_unit
  | "arrange" ->
      if not (List.mem target [ "grid"; "tiers"; "flow"; "verticals"; "aspects"; "weight" ]) then
        reject 400 "Arrangement must be grid, tiers, flow, verticals, aspects, or weight.";
      s.arrangement <- target;
      publish s ("Arranged map by " ^ target ^ ".");
      Lwt.return_unit
  | _ ->
      if s.reader <> None && (action = "run_here" || action = "discard_draft"
        || String.starts_with ~prefix:"draft_" action) then reject 400 "Close the reader first.";
      (match action with
       | "draft_node" | "draft_edge" | "draft_note" | "draft_risk" | "draft_check" | "discard_draft" ->
           edit s action target query
       | _ -> navigate s action body revision target query);
      s.reader <- None;
      Lwt.return_unit

let handle s action body perform =
  let key = parse action body in
  let signature =
    action ^ Yojson.Safe.to_string (`Assoc (List.sort compare (to_assoc body)))
  in
  match List.assoc_opt key s.replies with
  | Some (prior, response) when prior = signature -> Lwt.return response
  | Some _ -> reject 409 "Request ID already used."
  | None ->
      let+ () = perform () in
      let response = snapshot s in
      s.replies <- List.take 64 ((key, (signature, response)) :: s.replies);
      response
