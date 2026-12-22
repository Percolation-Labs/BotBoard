open Experiment_types

let contains text part =
  let rec scan at =
    at + String.length part <= String.length text
    && (String.sub text at (String.length part) = part || scan (at + 1))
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

let parse raw =
  let fields = String.split_on_char '\000' raw in
  let rec loop rows = function
    | sha :: date :: subject :: paths :: rest
      when String.length sha = 40 || String.length sha = 64 ->
        let first =
          if String.starts_with ~prefix:"\n" paths then
            String.sub paths 1 (String.length paths - 1)
          else paths
        in
        let rec take acc = function
          | "" :: more -> (List.rev acc, more)
          | path :: more -> take (path :: acc) more
          | [] -> (List.rev acc, [])
        in
        let files, rest = take [ first ] rest in
        let files =
          List.filter (fun path -> path <> "" && file_path path) files
        in
        loop ({ sha; date; subject; files } :: rows) rest
    | _ :: rest -> loop rows rest
    | [] -> List.rev rows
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
