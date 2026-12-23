open Yojson.Safe.Util

let is_interface_file path =
  let base = Filename.basename path |> String.lowercase_ascii in
  Filename.check_suffix base ".mli"
  || Filename.check_suffix base ".pyi"
  || Filename.check_suffix base ".d.ts"
  || Filename.check_suffix base ".proto"
  || Filename.check_suffix base ".graphql"
  || Filename.check_suffix base ".h"
  || Filename.check_suffix base ".hpp"
  || base = "lib.rs" || base = "mod.rs" || base = "schema.ts"
  || base = "types.ts" || base = "index.d.ts" || base = "__init__.py"
  || (String.starts_with ~prefix:"protocol/" path && Filename.check_suffix base ".md")

let read_regular_capped ?(limit = 524_288) path =
  try
    let st = Unix.lstat path in
    if st.Unix.st_kind <> Unix.S_REG || st.Unix.st_size > limit then None
    else
      let ic = open_in_bin path in
      Fun.protect
        ~finally:(fun () -> close_in_noerr ic)
        (fun () ->
          let buf = Bytes.create (min st.Unix.st_size limit) in
          let n = input ic buf 0 (Bytes.length buf) in
          Some (Bytes.sub_string buf 0 n))
  with _ -> None

let project_modules_from config paths =
  match read_regular_capped config with
  | None -> []
  | Some raw ->
      try
        let path_set = Hashtbl.create (max 64 (List.length paths)) in
        List.iter (fun p -> Hashtbl.replace path_set p ()) paths;
        let json = Yojson.Safe.from_string raw in
        member "modules" json |> to_assoc
        |> List.filter_map (fun (name, files) ->
               let source_files =
                 (match files with `List rows -> rows | _ -> [])
                 |> List.filter_map (function `String p -> Some p | _ -> None)
                 |> List.filter (Hashtbl.mem path_set)
               in
               if source_files = [] then None
               else Some (name, "\000" ^ String.concat "\000" source_files ^ "\000", []))
      with _ -> []

let project_modules root paths =
  project_modules_from (Filename.concat root ".botboard/project.json") paths

let clean_quotes value =
  let value = String.trim value in
  if String.length value > 1 && value.[0] = '"' && value.[String.length value - 1] = '"' then
    String.sub value 1 (String.length value - 2)
  else value

let cargo_manifests root paths =
  let manifests = List.filter (fun p -> Filename.basename p = "Cargo.toml") paths in
  List.filter_map
    (fun path ->
      match read_regular_capped (Filename.concat root path) with
      | None -> None
      | Some text ->
          let section = ref "" and name = ref None and deps = ref [] in
          String.split_on_char '\n' text
          |> List.iter (fun line ->
                 let line = String.trim line in
                 if String.starts_with ~prefix:"[" line then section := line
                 else if !section = "[package]" && String.starts_with ~prefix:"name" line then
                   match String.split_on_char '=' line with
                   | _ :: value :: _ ->
                       name := Some (String.trim value |> String.split_on_char ' ' |> List.hd)
                   | _ -> ()
                 else if List.mem !section [ "[dependencies]"; "[dev-dependencies]"; "[build-dependencies]" ] then
                   match String.split_on_char '=' line with
                   | key :: _ when String.trim key <> "" && (String.trim key).[0] <> '#' ->
                       deps := String.trim key :: !deps
                   | _ -> ());
          Option.map
            (fun pkg -> (clean_quotes pkg, Filename.dirname path, List.sort_uniq String.compare !deps))
            !name)
    manifests
  |> List.sort (fun (_, a, _) (_, b, _) -> compare (String.length b) (String.length a))

let parse_dune_stanza text =
  let tokens =
    text
    |> String.map (function '(' | ')' | '\n' | '\r' | '\t' -> ' ' | c -> c)
    |> String.split_on_char ' '
    |> List.filter (fun s -> s <> "")
  in
  let rec scan name deps = function
    | ("library" | "executable") :: "name" :: n :: rest -> scan (Some n) deps rest
    | "libraries" :: rest ->
        let rec take acc = function
          | ("modules" | "preprocess" | "public_name" | "name" | "flags" | "foreign_stubs" | "c_library_flags" | "deps") :: _ as rem ->
              (acc, rem)
          | tok :: rem -> take (tok :: acc) rem
          | [] -> (acc, [])
        in
        let found, rem = take [] rest in
        scan name (found @ deps) rem
    | _ :: rest -> scan name deps rest
    | [] -> (name, List.sort_uniq String.compare deps)
  in
  scan None [] tokens

let dune_packages root paths =
  let dirs =
    paths
    |> List.filter (fun p -> Filename.check_suffix p ".ml" || Filename.check_suffix p ".mli")
    |> List.map Filename.dirname
    |> List.sort_uniq String.compare
  in
  List.filter_map
    (fun dir ->
      let dune_file = Filename.concat (Filename.concat root dir) "dune" in
      match read_regular_capped dune_file with
      | None -> None
      | Some text ->
          let name, deps = parse_dune_stanza text in
          let label = Option.value ~default:(if dir = "." then "root" else dir) name in
          Some (label, dir, deps))
    dirs
  |> List.sort (fun (_, a, _) (_, b, _) -> compare (String.length b) (String.length a))

let python_packages paths =
  let py_files = List.filter (fun p -> Filename.check_suffix p ".py") paths in
  if List.length py_files < 3 then []
  else
    let groups = Hashtbl.create 32 in
    List.iter
      (fun path ->
        let parts = String.split_on_char '/' path in
        let root_dir =
          match parts with
          | "src" :: pkg :: sub :: _ :: _ -> "src/" ^ pkg ^ "/" ^ sub
          | "src" :: pkg :: _ :: _ -> "src/" ^ pkg
          | pkg :: sub :: _ :: _ when pkg <> "tests" && pkg <> "test" -> pkg ^ "/" ^ sub
          | pkg :: _ :: _ -> pkg
          | _ -> "."
        in
        Hashtbl.replace groups root_dir ())
      py_files;
    if Hashtbl.length groups < 2 then []
    else
      Hashtbl.fold (fun dir () acc -> (dir, dir, []) :: acc) groups []
      |> List.sort (fun (_, a, _) (_, b, _) -> compare (String.length b) (String.length a))

let dir_packages ~ext paths =
  let matching = List.filter (fun p -> List.exists (Filename.check_suffix p) ext) paths in
  if List.length matching < 3 then []
  else
    let groups = Hashtbl.create 32 in
    List.iter
      (fun path ->
        let parts = String.split_on_char '/' path in
        let root_dir =
          match parts with
          | ("src" | "packages") :: pkg :: sub :: _ :: _ -> List.hd parts ^ "/" ^ pkg ^ "/" ^ sub
          | ("src" | "packages") :: pkg :: _ :: _ -> List.hd parts ^ "/" ^ pkg
          | pkg :: sub :: _ :: _ when pkg <> "tests" && pkg <> "test" -> pkg ^ "/" ^ sub
          | pkg :: _ :: _ -> pkg
          | _ -> "."
        in
        Hashtbl.replace groups root_dir ())
      matching;
    if Hashtbl.length groups < 2 then []
    else
      Hashtbl.fold (fun dir () acc -> (dir, dir, []) :: acc) groups []
      |> List.sort (fun (_, a, _) (_, b, _) -> compare (String.length b) (String.length a))

let detect ?map_file root paths =
  match map_file with
  | Some custom ->
      let mapped = project_modules_from custom paths in
      if mapped = [] then
        raise (Experiment_types.Invalid ("Counterfactual map matched zero repository source files: " ^ custom));
      ( mapped,
        "Counterfactual BotBoard module map (" ^ Filename.basename custom ^ ")",
        "Counterfactual module ownership; static imports extracted separately" )
  | None ->
      let mapped = project_modules root paths in
      if mapped <> [] then
        ( mapped,
          "BotBoard declared module map",
          "Module ownership only; static imports are extracted separately" )
      else
        let cargo = cargo_manifests root paths in
        if List.length cargo >= 2 then
          ( cargo,
            "Cargo package and direct dependency boundaries",
            "Cargo dependency keys; target-specific dependency tables are not resolved" )
        else
          let dune = dune_packages root paths in
          if List.length dune >= 2 then
            ( dune,
              "OCaml Dune library and executable boundaries",
              "Dune library declarations and static module imports" )
          else if cargo <> [] then
            ( cargo, "Cargo package and direct dependency boundaries", "Cargo dependency keys" )
          else
            let go = dir_packages ~ext:[ ".go" ] paths in
            if go <> [] then
              ( go, "Go package directory boundaries", "Static Go import edges" )
            else
              let ts = dir_packages ~ext:[ ".ts"; ".tsx" ] paths in
              if ts <> [] then
                ( ts, "TypeScript package directory boundaries", "Static TypeScript import edges" )
              else
                let py = python_packages paths in
                if py <> [] then
                  ( py, "Python package directory boundaries", "Static Python import edges" )
                else
                  ( [], "top-level directories", "Static source import edges where supported" )

let make_classifier packages =
  let exact = Hashtbl.create 256 in
  let prefixes = ref [] in
  List.iter
    (fun (name, root, _) ->
      if String.starts_with ~prefix:"\000" root then
        String.split_on_char '\000' root
        |> List.iter (fun p -> if p <> "" then Hashtbl.replace exact p name)
      else prefixes := (name, root) :: !prefixes)
    packages;
  let prefixes =
    List.sort (fun (_, a) (_, b) -> compare (String.length b) (String.length a)) !prefixes
  in
  fun path ->
    match Hashtbl.find_opt exact path with
    | Some name -> Some name
    | None -> (
        match
          List.find_opt
            (fun (_, root) -> root = "." || String.starts_with ~prefix:(root ^ "/") path)
            prefixes
        with
        | Some (name, _) -> Some name
        | None -> if packages = [] then Some (Experiment_history.dir path) else None)
