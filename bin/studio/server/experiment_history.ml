open Experiment_types

let contains text part =
  let plen = String.length part and tlen = String.length text in
  let rec scan at =
    at + plen <= tlen && (String.sub text at plen = part || scan (at + 1))
  in
  scan 0

let file_path path =
  let ignored = [ "target"; "vendor"; ".git"; "node_modules"; "generated" ] in
  (not
     (List.exists
        (fun part ->
          path = part
          || String.starts_with ~prefix:(part ^ "/") path
          || contains path ("/" ^ part ^ "/"))
        ignored))
  && List.exists
       (Filename.check_suffix path)
       [
         ".rs";
         ".toml";
         ".ml";
         ".mli";
         ".ts";
         ".tsx";
         ".js";
         ".jsx";
         ".go";
         ".py";
         ".c";
         ".h";
       ]

let strip_leading_nl s =
  let len = String.length s in
  let rec first i = if i < len && (s.[i] = '\n' || s.[i] = '\r') then first (i + 1) else i in
  let i = first 0 in
  if i = 0 then s else String.sub s i (len - i)

let is_sha s =
  let n = String.length s in
  (n = 40 || n = 64)
  && String.for_all (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false) s

let parse_stat token =
  let s = strip_leading_nl token in
  match String.split_on_char '\t' s with
  | [ add_s; del_s; path ] when path <> "" && file_path path ->
      let added = Option.value ~default:0 (int_of_string_opt add_s) in
      let deleted = Option.value ~default:0 (int_of_string_opt del_s) in
      Some { path; added; deleted }
  | _ -> None

let parse raw =
  let fields = String.split_on_char '\000' raw in
  let rec take_stats acc = function
    | [] -> (List.rev acc, [])
    | "" :: rest -> (List.rev acc, rest)
    | token :: rest ->
        let clean = strip_leading_nl token in
        if is_sha clean && not (String.contains clean '\t') then
          (List.rev acc, token :: rest)
        else
          let acc = match parse_stat token with Some st -> st :: acc | None -> acc in
          take_stats acc rest
  in
  let rec loop rows = function
    | raw_sha :: ts_s :: date :: subject :: rest ->
        let sha = strip_leading_nl raw_sha in
        if is_sha sha then
          let timestamp = Option.value ~default:0 (int_of_string_opt ts_s) in
          let stats, next = take_stats [] rest in
          let files = List.map (fun st -> st.path) stats in
          loop ({ sha; timestamp; date; subject; files; stats } :: rows) next
        else loop rows (ts_s :: date :: subject :: rest)
    | _ -> List.rev rows
  in
  loop [] fields

let pairs files =
  let files = List.sort_uniq String.compare files in
  let rec each acc = function
    | [] -> acc
    | file :: rest ->
        let acc =
          List.fold_left (fun acc other -> (file, other) :: acc) acc rest
        in
        each acc rest
  in
  each [] files

let dir path =
  match String.split_on_char '/' path with
  | first :: _ :: _ -> first
  | _ -> "root"
