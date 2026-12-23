let is_manifest_file path =
  Filename.check_suffix (String.lowercase_ascii path) ".toml"

let is_test_file path =
  let low = String.lowercase_ascii path in
  let base = Filename.basename low in
  String.starts_with ~prefix:"test/" low
  || String.starts_with ~prefix:"tests/" low
  || Experiment_history.contains low "/test/"
  || Experiment_history.contains low "/tests/"
  || String.starts_with ~prefix:"test_" base
  || Filename.check_suffix base "_test.ml"
  || Filename.check_suffix base "_test.py"
  || Filename.check_suffix base "_test.rs"
  || Filename.check_suffix base "_test.go"
  || Filename.check_suffix base ".test.ts"
  || Filename.check_suffix base ".test.tsx"
  || Filename.check_suffix base ".spec.ts"

let read_capped path =
  try
    let st = Unix.lstat path in
    if st.Unix.st_kind <> Unix.S_REG || st.Unix.st_size > 524_288 then None
    else Some (In_channel.with_open_bin path In_channel.input_all)
  with _ -> None

let count_lines text =
  let len = String.length text in
  if len = 0 then 0
  else
    let rec loop i n =
      if i >= len then if text.[len - 1] = '\n' then n else n + 1
      else loop (i + 1) (if text.[i] = '\n' then n + 1 else n)
    in
    loop 0 0

let is_ident_char = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
  | _ -> false

let token_after prefix line =
  let plen = String.length prefix in
  if not (String.starts_with ~prefix line) then None
  else
    let rest = String.sub line plen (String.length line - plen) |> String.trim in
    let rec take i = if i < String.length rest && is_ident_char rest.[i] then take (i + 1) else i in
    let k = take 0 in
    if k > 0 then Some (String.sub rest 0 k) else None

let ocaml_module_name path =
  Filename.basename path |> Filename.remove_extension |> String.capitalize_ascii

let extract_ocaml mod_index path text =
  let dir = Filename.dirname path in
  let found = Hashtbl.create 16 in
  let add_mod name =
    if name <> "Main" then
      match Hashtbl.find_opt mod_index name with
      | None -> ()
      | Some targets ->
          let non_self = List.filter (fun t -> t <> path) targets in
          let same_dir = List.filter (fun t -> Filename.dirname t = dir) non_self in
          let chosen =
            if same_dir <> [] then same_dir
            else if List.length non_self <= 2 then non_self
            else []
          in
          List.iter (fun t -> Hashtbl.replace found t ()) chosen
  in
  let len = String.length text in
  let rec scan i =
    if i >= len then ()
    else if text.[i] >= 'A' && text.[i] <= 'Z' then (
      let rec end_id j = if j < len && is_ident_char text.[j] then end_id (j + 1) else j in
      let j = end_id (i + 1) in
      if j < len && text.[j] = '.' then add_mod (String.sub text i (j - i));
      scan j)
    else scan (i + 1)
  in
  String.split_on_char '\n' text
  |> List.iter (fun raw -> Option.iter add_mod (token_after "open " (String.trim raw)));
  scan 0;
  Hashtbl.fold (fun t () acc -> t :: acc) found []

let resolve_rel_ts path_set dir spec =
  if not (String.starts_with ~prefix:"." spec) then []
  else
    let rec norm acc = function
      | [] -> List.rev acc
      | "." :: rest -> norm acc rest
      | ".." :: rest -> (match acc with _ :: tl -> norm tl rest | [] -> norm [] rest)
      | seg :: rest -> norm (seg :: acc) rest
    in
    let base_parts = if dir = "." then [] else String.split_on_char '/' dir in
    let full = norm [] (base_parts @ String.split_on_char '/' spec) |> String.concat "/" in
    [ full; full ^ ".ts"; full ^ ".tsx"; full ^ ".js"; full ^ ".jsx"; full ^ "/index.ts"; full ^ "/index.tsx" ]
    |> List.filter (Hashtbl.mem path_set)

let extract_ts path_set path text =
  let dir = Filename.dirname path and found = Hashtbl.create 8 in
  let quote_span s c =
    match String.index_opt s c with
    | Some i -> (match String.index_from_opt s (i + 1) c with Some j -> Some (String.sub s (i + 1) (j - i - 1)) | None -> None)
    | None -> None
  in
  String.split_on_char '\n' text
  |> List.iter (fun raw ->
         let line = String.trim raw in
         if String.starts_with ~prefix:"import " line || String.starts_with ~prefix:"export " line then
           let spec = match quote_span line '\'' with Some v -> Some v | None -> quote_span line '"' in
           Option.iter (fun sp -> List.iter (fun t -> if t <> path then Hashtbl.replace found t ()) (resolve_rel_ts path_set dir sp)) spec);
  Hashtbl.fold (fun t () acc -> t :: acc) found []

let extract_py stem_index path text =
  let found = Hashtbl.create 8 in
  let add_mod dotted =
    let slash = String.map (fun c -> if c = '.' then '/' else c) dotted in
    let hit key =
      match Hashtbl.find_opt stem_index key with
      | Some ts when List.length ts <= 3 -> List.iter (fun t -> if t <> path then Hashtbl.replace found t ()) ts
      | _ -> ()
    in
    hit slash;
    match String.split_on_char '/' slash |> List.rev with
    | _ :: rest when rest <> [] -> hit (String.concat "/" (List.rev rest))
    | _ -> ()
  in
  String.split_on_char '\n' text
  |> List.iter (fun raw ->
         let line = String.trim raw in
         if String.starts_with ~prefix:"from " line then
           (match String.split_on_char ' ' line with _ :: t :: _ -> add_mod (String.trim t) | _ -> ())
         else if String.starts_with ~prefix:"import " line then
           (match String.split_on_char ' ' line with
           | _ :: t :: _ -> add_mod (String.split_on_char ',' t |> List.hd |> String.trim)
           | _ -> ()));
  Hashtbl.fold (fun t () acc -> t :: acc) found []

let extract_rust stem_index path text =
  let dir = Filename.dirname path and found = Hashtbl.create 8 in
  let add_key key =
    match Hashtbl.find_opt stem_index key with
    | Some ts when List.length ts <= 3 -> List.iter (fun t -> if t <> path then Hashtbl.replace found t ()) ts
    | _ -> ()
  in
  String.split_on_char '\n' text
  |> List.iter (fun raw ->
         let line = String.trim raw in
         if String.starts_with ~prefix:"mod " line || String.starts_with ~prefix:"pub mod " line then
           let off = if String.starts_with ~prefix:"pub mod " line then 8 else 4 in
           let rest = String.sub line off (String.length line - off) in
           let name = String.split_on_char ';' rest |> List.hd |> String.split_on_char ' ' |> List.hd |> String.trim in
           if name <> "" then add_key (if dir = "." then name else dir ^ "/" ^ name)
         else if String.starts_with ~prefix:"use " line then
           let rest = String.sub line 4 (String.length line - 4) in
           let parts = String.split_on_char ':' rest |> List.filter (fun s -> s <> "") in
           match parts with
           | "crate" :: seg :: _ | "super" :: seg :: _ | seg :: _ ->
               let clean = String.split_on_char ';' seg |> List.hd |> String.split_on_char '{' |> List.hd |> String.trim in
               if clean <> "" then add_key clean
           | _ -> ());
  Hashtbl.fold (fun t () acc -> t :: acc) found []

let extract_go stem_index path text =
  let found = Hashtbl.create 8 in
  String.split_on_char '\n' text
  |> List.iter (fun raw ->
         let line = String.trim raw in
         match String.index_opt line '"' with
         | Some i -> (
             match String.index_from_opt line (i + 1) '"' with
             | Some j ->
                 let spec = String.sub line (i + 1) (j - i - 1) in
                 let parts = String.split_on_char '/' spec |> List.rev in
                 let key = match parts with last :: _ -> last | [] -> "" in
                 if key <> "" then
                   (match Hashtbl.find_opt stem_index key with
                   | Some ts when List.length ts <= 4 ->
                       List.iter (fun t -> if t <> path then Hashtbl.replace found t ()) ts
                   | _ -> ())
             | None -> ())
         | None -> ());
  Hashtbl.fold (fun t () acc -> t :: acc) found []

let tarjan_cycles nodes edges_of =
  let index = ref 0 and stack = ref [] and cycles = ref [] in
  let on_stack = Hashtbl.create 64 and idx_map = Hashtbl.create 64 and low_map = Hashtbl.create 64 in
  let rec visit v =
    Hashtbl.replace idx_map v !index;
    Hashtbl.replace low_map v !index;
    incr index;
    stack := v :: !stack;
    Hashtbl.replace on_stack v true;
    List.iter
      (fun w ->
        if not (Hashtbl.mem idx_map w) then (
          visit w;
          Hashtbl.replace low_map v (min (Hashtbl.find low_map v) (Hashtbl.find low_map w)))
        else if Option.value ~default:false (Hashtbl.find_opt on_stack w) then
          Hashtbl.replace low_map v (min (Hashtbl.find low_map v) (Hashtbl.find idx_map w)))
      (edges_of v);
    if Hashtbl.find low_map v = Hashtbl.find idx_map v then (
      let rec pop acc =
        match !stack with
        | [] -> acc
        | w :: tl ->
            stack := tl;
            Hashtbl.replace on_stack w false;
            if w = v then w :: acc else pop (w :: acc)
      in
      let scc = pop [] in
      if List.length scc >= 2 then cycles := List.sort String.compare scc :: !cycles)
  in
  List.iter (fun n -> if not (Hashtbl.mem idx_map n) then visit n) nodes;
  !cycles

type graph = {
  file_sizes : (string, int * int) Hashtbl.t;
  file_edges : (string * string, unit) Hashtbl.t;
  fan_in : (string, int) Hashtbl.t;
  group_edges : (string, string list) Hashtbl.t;
  groups : string list;
}

let extract_graph ~root ~paths ~packages ~classify =
  let sample = List.take 4000 paths in
  let path_set = Hashtbl.create (max 64 (List.length sample)) in
  let ocaml_idx = Hashtbl.create 256 and stem_idx = Hashtbl.create 512 in
  let add_idx tbl k v = Hashtbl.replace tbl k (v :: Option.value ~default:[] (Hashtbl.find_opt tbl k)) in
  List.iter
    (fun (pkg_name, pkg_root, _) ->
      if not (String.starts_with ~prefix:"\000" pkg_root) then
        let rust_ident = String.map (fun c -> if c = '-' then '_' else c) pkg_name in
        let lib_rs = if pkg_root = "." then "src/lib.rs" else pkg_root ^ "/src/lib.rs" in
        add_idx stem_idx rust_ident lib_rs)
    packages;
  List.iter
    (fun p ->
      Hashtbl.replace path_set p ();
      if Filename.check_suffix p ".ml" || Filename.check_suffix p ".mli" then
        add_idx ocaml_idx (ocaml_module_name p) p;
      let no_ext = Filename.remove_extension p in
      add_idx stem_idx no_ext p;
      add_idx stem_idx (Filename.basename no_ext) p;
      if Filename.basename p = "__init__.py" || Filename.basename p = "mod.rs" then
        add_idx stem_idx (Filename.dirname p) p)
    sample;
  let file_sizes = Hashtbl.create (max 64 (List.length sample)) in
  let file_edges = Hashtbl.create 1024 and fan_in = Hashtbl.create 256 in
  let group_edges = Hashtbl.create 128 and group_set = Hashtbl.create 64 in
  List.iter
    (fun (pkg_name, _, deps) ->
      Hashtbl.replace group_set pkg_name ();
      List.iter
        (fun dep ->
          if dep <> pkg_name then
            let cur = Option.value ~default:[] (Hashtbl.find_opt group_edges pkg_name) in
            if not (List.mem dep cur) then Hashtbl.replace group_edges pkg_name (dep :: cur))
        deps)
    packages;
  List.iter
    (fun p ->
      Option.iter (fun g -> Hashtbl.replace group_set g ()) (classify p);
      match read_capped (Filename.concat root p) with
      | None -> ()
      | Some text ->
          Hashtbl.replace file_sizes p (count_lines text, String.length text);
          let targets =
            if Filename.check_suffix p ".ml" || Filename.check_suffix p ".mli" then extract_ocaml ocaml_idx p text
            else if List.exists (Filename.check_suffix p) [ ".ts"; ".tsx"; ".js"; ".jsx" ] then extract_ts path_set p text
            else if Filename.check_suffix p ".py" then extract_py stem_idx p text
            else if Filename.check_suffix p ".rs" then extract_rust stem_idx p text
            else if Filename.check_suffix p ".go" then extract_go stem_idx p text
            else []
          in
          let src_g = classify p in
          List.iter
            (fun t ->
              Hashtbl.replace file_edges (p, t) ();
              Hashtbl.replace fan_in t (1 + Option.value ~default:0 (Hashtbl.find_opt fan_in t));
              match (src_g, classify t) with
              | Some sg, Some tg when sg <> tg ->
                  let cur = Option.value ~default:[] (Hashtbl.find_opt group_edges sg) in
                  if not (List.mem tg cur) then Hashtbl.replace group_edges sg (tg :: cur)
              | _ -> ())
            targets)
    sample;
  let groups = Hashtbl.fold (fun g () acc -> g :: acc) group_set [] in
  { file_sizes; file_edges; fan_in; group_edges; groups }
