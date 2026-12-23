open Lwt.Syntax
open Catalog
open Yojson.Safe.Util

exception Invalid of string
let invalid message = raise (Invalid message)

let git ?(limit = 4_194_304) args =
  let cmd = ("git", Array.of_list ("git" :: "--literal-pathspecs" :: args)) in
  Lwt_process.with_process_in ~timeout:10. ~stdin:`Dev_null ~stderr:`Dev_null cmd
    (fun p ->
      let output = Buffer.create 4096 in
      let rec read () =
        let* chunk = Lwt_io.read ~count:8192 p#stdout in
        if chunk = "" then Lwt.return_unit
        else if Buffer.length output + String.length chunk > limit then (
          p#terminate;
          invalid "Too large to preview. Choose a smaller file or diff.")
        else (Buffer.add_string output chunk; read ())
      in
      let* () = read () in
      let+ status = p#status in
      if status <> Unix.WEXITED 0 then invalid "Git object unavailable.";
      let raw = Buffer.contents output in
      if not (String.is_valid_utf_8 raw) then invalid "Unsupported text encoding.";
      raw)

let project_map ~git ~commit =
  let optional_file path =
    Lwt.catch
      (fun () -> let+ raw=git ["show";commit ^ ":" ^ path] in Some raw)
      (fun _ -> Lwt.return_none)
  in
  let* map = optional_file ".botboard/project.json" in
  match map with
  | None -> Lwt.return {Project_map.modules=[];nodes=[];edges=[];
      warning="Commit .botboard/project.json to show the project schematic."}
  | Some map ->
      let* topology = optional_file ".botboard/studio.json" in
      let* legacy = optional_file "surfaces.json" in
      let parse = Option.map (fun raw -> try Yojson.Safe.from_string raw with _ -> `Null) in
      let project = try Yojson.Safe.from_string map with _ -> `Null in
      let parsed_legacy = parse legacy in
      let legacy_warning = match parsed_legacy with
        | Some (`Assoc _) | None -> ""
        | Some _ -> "Invalid surfaces.json; derived schematic shown without legacy connections." in
      let graph = Project_map.load ~project ~topology:(parse topology)
          ~legacy:(if legacy_warning = "" then parsed_legacy else None) in
      let graph = if legacy_warning = "" || graph.warning <> "" then graph
        else {graph with warning=legacy_warning} in
      Lwt.return graph

let metadata body prefix =
  String.split_on_char '\n' body |> List.find_map (field prefix)
  |> Option.value ~default:"—"

(* Restrict access to mapped code, tests and public project documents.
   The map is taken from the current committed source, never a client path. *)
let mapped head =
  let+ raw = git ["cat-file"; "blob"; head ^ ":.botboard/project.json"] in
  Yojson.Safe.from_string raw |> member "modules" |> to_assoc
  |> List.concat_map (fun (_, paths) -> to_list paths |> List.map to_string)
  |> List.filter (fun name -> not (String.starts_with ~prefix:"." name))

let history commit =
  let* allowed = mapped commit in
  let+ raw = git ["-c"; "core.quotepath=false"; "log"; "--first-parent"; "-n"; "500";
    "--name-only"; "--no-renames";
    "--format=%x00%H%x00%P%x00%aI%x00%an%x00%s%x00%b%x00"; "--end-of-options"; commit] in
  let rec parse = function
    | sha :: parents :: date :: author :: subject :: body :: paths :: rest ->
        let summary = String.concat " · "
          [String.sub sha 0 8; date; author; metadata body "Agent:"] in
        let parent = "card/" ^ metadata body "Card:" in
        let visible, other = String.split_on_char '\n' paths
          |> List.filter ((<>) "") |> List.partition (fun path -> List.mem path allowed) in
        let hidden = if other=[] then "" else "Other paths\n" ^ String.concat "\n" other in
        let item = record ~parent ("commit/" ^ sha) subject summary
          ["Git " ^ sha; "Parents " ^ parents; String.trim body;
           hidden; "Changed files\n" ^ String.concat "\n" visible] in
        item :: source sha subject body @ parse rest
    | _ -> []
  in parse (List.tl (String.split_on_char '\000' raw))

let tree allowed sha =
  let+ raw = git ["ls-tree"; "-rz"; "--end-of-options"; sha] in
  String.split_on_char '\000' raw |> List.filter_map (fun row ->
    match String.index_opt row '\t' with
    | Some tab ->
        let meta = String.sub row 0 tab in
        let path = String.sub row (tab + 1) (String.length row - tab - 1) in
        if String.starts_with ~prefix:"100" meta && List.mem path allowed then Some path
        else None
    | None -> None)

let content sha path =
  let+ raw = git ~limit:262144 ["cat-file"; "blob"; sha ^ ":" ^ path] in
  if String.contains raw '\000' then invalid "Binary file.";
  raw

let diagram sha _files =
  let+ graph = project_map ~git:(fun args -> git args) ~commit:sha in
  if graph.modules = [] then invalid (if graph.warning = "" then
    "No project map at this commit." else graph.warning);
  let items, _warning = architecture graph in
  List.map (fun i -> json {i with checks=[]}) items

let default_base sha =
  let+ line = git ["rev-list"; "--parents"; "-1"; sha] in
  match String.split_on_char ' ' (String.trim line) with
  | _ :: parent :: _ -> parent
  | _ -> ""

let compare_args sha base =
  if base = "" then ["show"; "--format="; "--root"; sha]
  else ["diff"; base; sha]

let diff_args sha base paths =
  compare_args sha base @ ["--no-renames"; "--no-textconv"; "--no-ext-diff"; "--no-color"; "--"] @ paths

let changed sha base paths =
  if paths = [] then Lwt.return []
  else
    let+ raw = git (compare_args sha base @
      ["--name-only"; "-z"; "--no-renames"; "--no-ext-diff"; "--no-textconv"; "--"] @ paths) in
    String.split_on_char '\000' raw |> List.filter ((<>) "")

let display kind sha base files changes path =
  match kind with
  | "historical" -> let+ items = diagram sha files in ("", items)
  | "source" ->
      if not (List.mem path files) then invalid "Choose a listed source file.";
      let+ text = content sha path in (text, [])
  | "diff" ->
      if path <> "" && not (List.mem path files || List.mem path changes) then
        invalid "Choose a listed path.";
      let paths = if path = "" then changes else [path] in
      if paths = [] then Lwt.return ("", [])
      else let+ text = git ~limit:262144 (diff_args sha base paths) in (text, [])
  | _ -> Lwt.return ("", [])

let read items head kind target path base =
  let sha = if target = "" then head else target in
  let validate id =
    if find items ("commit/" ^ id) = None then invalid "Choose a commit from History."
  in
  validate sha;
  if base <> "" then validate base;
  let* base = if base = "" then default_base sha else Lwt.return base in
  let* allowed = mapped head in
  let* files = tree allowed sha in
  let* before = if base = "" then Lwt.return [] else tree allowed base in
  let* changes = changed sha base (List.sort_uniq String.compare (files @ before)) in
  let+ text, nodes = display kind sha base files changes path in
  `Assoc ["kind",`String kind; "sha",`String sha; "base",`String base;
    "path",`String path; "files",texts files; "changed",texts changes;
    "content",`String text; "items",`List nodes]
