open Experiment_types
open Yojson.Safe.Util

let package_manifests root paths =
  let manifests =
    List.filter (fun p -> Filename.basename p = "Cargo.toml") paths
  in
  List.filter_map
    (fun path ->
      try
        let text =
          In_channel.with_open_text
            (Filename.concat root path)
            In_channel.input_all
        in
        let section = ref "" and name = ref None and deps = ref [] in
        String.split_on_char '\n' text
        |> List.iter (fun line ->
            let line = String.trim line in
            if String.starts_with ~prefix:"[" line then section := line
            else if
              !section = "[package]" && String.starts_with ~prefix:"name" line
            then
              match String.split_on_char '=' line with
              | _ :: value :: _ ->
                  name :=
                    Some
                      (String.trim value |> String.split_on_char ' ' |> List.hd)
              | _ -> ()
            else if
              List.mem !section
                [
                  "[dependencies]"; "[dev-dependencies]"; "[build-dependencies]";
                ]
            then
              match String.split_on_char '=' line with
              | key :: _ -> deps := String.trim key :: !deps
              | _ -> ());
        let clean_name value =
          let value = String.trim value in
          if String.length value > 1 && value.[0] = '"' then
            String.sub value 1 (String.length value - 2)
          else value
        in
        Option.map
          (fun package ->
            ( clean_name package,
              Filename.dirname path,
              List.sort_uniq String.compare !deps ))
          !name
      with Sys_error _ -> None)
    manifests

let project_modules root paths =
  let config = Filename.concat root ".botboard/project.json" in
  if not (Sys.file_exists config) then []
  else
    try
      let json = Yojson.Safe.from_file config in
      member "modules" json |> to_assoc
      |> List.filter_map (fun (name, files) ->
          let source_files =
            (match files with `List rows -> rows | _ -> [])
            |> List.filter_map (function `String path -> Some path | _ -> None)
            |> List.filter (fun path -> List.mem path paths)
          in
          if source_files = [] then None
          else Some (name, "\000" ^ String.concat "\000" source_files ^ "\000", []))
    with _ -> []

let package_for packages path =
  packages
  |> List.find_map (fun (name, root, _) ->
      if String.starts_with ~prefix:"\000" root then
        (if List.mem path (String.split_on_char '\000' root) then Some name else None)
      else if root = "." || String.starts_with ~prefix:(root ^ "/") path then
        Some name
      else None)

let package_link packages left right =
  let deps name =
    List.assoc_opt name (List.map (fun (n, _, ds) -> (n, ds)) packages)
    |> Option.value ~default:[]
  in
  left = right || List.mem right (deps left) || List.mem left (deps right)

let package_match packages (a, b) =
  match (package_for packages a, package_for packages b) with
  | Some left, Some right -> package_link packages left right
  | _ -> false

let pair_counts commits =
  let counts = Hashtbl.create 8192 in
  List.iter
    (fun commit ->
      if List.length commit.files <= 40 then
        List.iter
          (fun pair ->
            Hashtbl.replace counts pair
              (1 + Option.value ~default:0 (Hashtbl.find_opt counts pair)))
          (Experiment_history.pairs commit.files))
    commits;
  Hashtbl.fold (fun pair count rows -> (pair, count) :: rows) counts []

let file_frequency commits =
  let counts = Hashtbl.create 2048 in
  List.iter
    (fun commit ->
      List.iter
        (fun file ->
          Hashtbl.replace counts file
            (1 + Option.value ~default:0 (Hashtbl.find_opt counts file)))
        (List.sort_uniq String.compare commit.files))
    commits;
  Hashtbl.fold (fun path count rows -> (path, count) :: rows) counts []

let package_candidates packages paths =
  let counts = Hashtbl.create 128 in
  List.iter
    (fun path ->
      Option.iter
        (fun name ->
          Hashtbl.replace counts name
            (1 + Option.value ~default:0 (Hashtbl.find_opt counts name)))
        (package_for packages path))
    paths;
  let rows =
    Hashtbl.fold (fun name count acc -> (name, count) :: acc) counts []
  in
  List.fold_left
    (fun total (a, n) ->
      List.fold_left
        (fun total (b, m) ->
          if a > b || not (package_link packages a b) then total
          else total + if a = b then n * (n - 1) / 2 else n * m)
        total rows)
    0 rows

let prediction predicted future predicate =
  let hits = List.filter predicate future |> List.length in
  let count = List.length future in
  `Assoc
    [
      ("predicted", `Int predicted);
      ("hits", `Int hits);
      ("of", `Int count);
      ("fraction", `Float (float hits /. float (max 1 count)));
      ("precision", `Float (float hits /. float (max 1 predicted)));
    ]

let touches commits paths =
  let paths = List.sort_uniq String.compare paths in
  let hit =
    List.filter
      (fun c -> List.exists (fun file -> List.mem file paths) c.files)
      commits
    |> List.length
  in
  `Assoc
    [
      ("commits", `Int hit);
      ("of", `Int (List.length commits));
      ("fraction", `Float (float hit /. float (max 1 (List.length commits))));
    ]

let model_predictions packages paths train future =
  let train_pairs = pair_counts train in
  let future_pairs = pair_counts future |> List.map fst in
  let strong = List.filter (fun (_, n) -> n >= 3) train_pairs in
  let boundary_pair (a, b) =
    if packages = [] then
      Some (Experiment_history.dir a <> Experiment_history.dir b)
    else
      match (package_for packages a, package_for packages b) with
      | Some left, Some right -> Some (left <> right)
      | _ -> None
  in
  let cross = List.filter (fun (pair, _) -> boundary_pair pair = Some true) strong in
  let classified =
    List.filter (fun (pair, _) -> boundary_pair pair <> None) strong
  in
  let hotspots =
    strong
    |> List.sort (fun (left_pair, left_count) (right_pair, right_count) ->
           let count_order = compare right_count left_count in
           if count_order <> 0 then count_order
           else compare left_pair right_pair)
    |> List.take 12
    |> List.map (fun ((left, right), count) ->
           let boundary =
             match boundary_pair (left, right) with
             | Some true -> "crosses"
             | Some false -> "within"
             | None -> "unmapped"
           in
           `Assoc
             [
               ("left", `String left);
               ("right", `String right);
               ("cochanges", `Int count);
               ("boundary", `String boundary);
             ])
  in
  let frequencies = file_frequency train in
  let busy_count = max 1 (List.length frequencies / 10) in
  let busiest =
    frequencies
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take busy_count |> List.map fst
  in
  let map =
    prediction (List.length strong) future_pairs (fun pair ->
        Option.value ~default:0 (List.assoc_opt pair train_pairs) >= 3)
  in
  let busy =
    prediction
      (busy_count * (busy_count - 1) / 2)
      future_pairs
      (fun (a, b) -> List.mem a busiest && List.mem b busiest)
  in
  let cargo =
    prediction
      (package_candidates packages paths)
      future_pairs (package_match packages)
  in
  let linked_files = List.concat_map (fun ((a, b), _) -> [ a; b ]) cross in
  let fix_commits =
    List.filter
      (fun c ->
        let subject = String.lowercase_ascii c.subject in
        List.exists
          (fun prefix -> String.starts_with ~prefix subject)
          [ "fix"; "revert"; "bugfix" ])
      future
  in
  let repairs =
    `Assoc
      [
        ("candidate_fix_or_revert_commits", `Int (List.length fix_commits));
        ( "touching_cross_boundary_linked_files",
          touches fix_commits linked_files );
        ("touching_busy_files", touches fix_commits busiest);
      ]
  in
  `Assoc
    [
      ("strong", `Int (List.length strong));
      ("cross", `Int (List.length cross));
      ("classified", `Int (List.length classified));
      ("unmapped", `Int (List.length strong - List.length classified));
      ("hotspots", `List hotspots);
      ("future_pairs", `Int (List.length future_pairs));
      ( "predictions",
        `Assoc
          [
            ("cochange_map", map);
            ("busy_files", busy);
            ("cargo_dependencies", cargo);
          ] );
      ("fix_proxy", repairs);
    ]

let excluded_subject subject =
  let subject = String.lowercase_ascii subject in
  List.exists
    (fun prefix -> String.starts_with ~prefix subject)
    [
      "format ";
      "format:";
      "rustfmt";
      "generated";
      "regenerate";
      "vendor";
      "rename ";
      "rename:";
    ]

let split_commits commits =
  let no_source, rest = List.partition (fun c -> c.files = []) commits in
  let large, rest = List.partition (fun c -> List.length c.files > 40) rest in
  let labelled, usable =
    List.partition (fun c -> excluded_subject c.subject) rest
  in
  (usable, List.length no_source, List.length large, List.length labelled)

let six_months_before date =
  try
    let year = int_of_string (String.sub date 0 4)
    and month = int_of_string (String.sub date 5 2)
    and day = int_of_string (String.sub date 8 2) in
    let year, month =
      if month <= 6 then (year - 1, month + 6) else (year, month - 6)
    in
    let leap = year mod 4 = 0 && (year mod 100 <> 0 || year mod 400 = 0) in
    let days =
      [|
        31; (if leap then 29 else 28); 31; 30; 31; 30; 31; 31; 30; 31; 30; 31;
      |]
    in
    Printf.sprintf "%04d-%02d-%02d" year month (min day days.(month - 1))
  with _ -> ""
