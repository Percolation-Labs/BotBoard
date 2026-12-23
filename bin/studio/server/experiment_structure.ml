open Experiment_types

type result = {
  file_sizes : (string, int * int) Hashtbl.t;
  structure_json : Yojson.Safe.t;
  promise_seams_json : Yojson.Safe.t;
}

let gini values =
  let arr = Array.of_list (List.filter (fun x -> x > 0) values) in
  let n = Array.length arr in
  if n <= 1 then 0.0
  else (
    Array.sort compare arr;
    let total = Array.fold_left (fun acc v -> acc +. float v) 0.0 arr in
    if total <= 0.0 then 0.0
    else
      let weighted = ref 0.0 in
      for i = 0 to n - 1 do
        weighted := !weighted +. (float (2 * (i + 1) - n - 1) *. float arr.(i))
      done;
      !weighted /. (float n *. total))

let percentile sorted p =
  let n = Array.length sorted in
  if n = 0 then 0
  else sorted.(min (n - 1) (max 0 (int_of_float (floor (p *. float (n - 1))))))

let analyze ~root ~paths ~packages ~classify ~usable ~strong_pairs =
  let g = Experiment_imports.extract_graph ~root ~paths ~packages ~classify in
  let locs = Hashtbl.fold (fun _ (l, _) acc -> l :: acc) g.file_sizes [] in
  let total_loc = List.fold_left ( + ) 0 locs in
  let total_bytes = Hashtbl.fold (fun _ (_, b) acc -> acc + b) g.file_sizes 0 in
  let sorted_locs = Array.of_list locs in
  Array.sort compare sorted_locs;
  let measured = Array.length sorted_locs in
  let compliant = List.filter (fun l -> l <= 300) locs |> List.length in
  let oversized =
    Hashtbl.fold (fun p (l, _) acc -> if l > 300 then (p, l) :: acc else acc) g.file_sizes []
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take 10
  in
  let top_fan_in =
    Hashtbl.fold (fun p c acc -> (p, c) :: acc) g.fan_in []
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take 10
  in
  let cycles =
    Experiment_imports.tarjan_cycles g.groups (fun grp ->
        Option.value ~default:[] (Hashtbl.find_opt g.group_edges grp))
  in
  let touch_counts = Hashtbl.create 1024 in
  List.iter
    (fun c ->
      List.iter
        (fun f -> Hashtbl.replace touch_counts f (1 + Option.value ~default:0 (Hashtbl.find_opt touch_counts f)))
        (List.sort_uniq String.compare c.files))
    usable;
  let touch_vals = Hashtbl.fold (fun _ v acc -> v :: acc) touch_counts [] in
  let top_contention =
    Hashtbl.fold (fun f v acc -> (f, v) :: acc) touch_counts []
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take 10
  in
  let direct_import a b = Hashtbl.mem g.file_edges (a, b) || Hashtbl.mem g.file_edges (b, a) in
  let group_import ga gb =
    List.mem gb (Option.value ~default:[] (Hashtbl.find_opt g.group_edges ga))
    || List.mem ga (Option.value ~default:[] (Hashtbl.find_opt g.group_edges gb))
  in
  let cross_strong =
    List.filter_map
      (fun ((a, b), n) ->
        match (classify a, classify b) with
        | Some ga, Some gb when ga <> gb -> Some (a, b, ga, gb, n)
        | _ -> None)
      strong_pairs
  in
  let prod_cross, test_cross =
    List.partition
      (fun (a, b, _, _, _) ->
        not
          (Experiment_imports.is_test_file a || Experiment_imports.is_test_file b
         || Experiment_imports.is_manifest_file a || Experiment_imports.is_manifest_file b))
      cross_strong
  in
  let prod_imported, prod_unimported =
    List.partition (fun (a, b, _, _, _) -> direct_import a b) prod_cross
  in
  let prod_no_group_edge =
    List.filter (fun (_, _, ga, gb, _) -> not (group_import ga gb)) prod_unimported
  in
  let seam_row (a, b, ga, gb, n) =
    `Assoc
      [
        ("left", `String a);
        ("right", `String b);
        ("left_group", `String ga);
        ("right_group", `String gb);
        ("cochanges", `Int n);
        ("group_imports_each_other", `Bool (group_import ga gb));
      ]
  in
  let top_seams =
    prod_unimported
    |> List.sort (fun (_, _, _, _, a) (_, _, _, _, b) -> compare b a)
    |> List.take 15
    |> List.map seam_row
  in
  let total_commits = max 1 (List.length usable) in
  let structure_json =
    `Assoc
      [
        ("files_measured", `Int measured);
        ("total_loc", `Int total_loc);
        ("total_bytes", `Int total_bytes);
        ("median_file_loc", `Int (percentile sorted_locs 0.5));
        ("p90_file_loc", `Int (percentile sorted_locs 0.9));
        ("max_file_loc", `Int (percentile sorted_locs 1.0));
        ("cap_300_compliant", `Int compliant);
        ("cap_300_compliance_fraction", `Float (float compliant /. float (max 1 measured)));
        ("oversized_file_count", `Int (measured - compliant));
        ("static_import_edges", `Int (Hashtbl.length g.file_edges));
        ("module_cycle_count", `Int (List.length cycles));
        ("module_cycles", `List (List.map (fun scc -> `List (List.map (fun s -> `String s) scc)) cycles));
        ("touch_gini", `Float (gini touch_vals));
        ("oversized_files", `List (List.map (fun (p, l) -> `Assoc [ ("path", `String p); ("loc", `Int l) ]) oversized));
        ("top_fan_in_files", `List (List.map (fun (p, c) -> `Assoc [ ("path", `String p); ("importers", `Int c) ]) top_fan_in));
        ( "top_contention_files",
          `List
            (List.map
               (fun (p, c) ->
                 `Assoc
                   [
                     ("path", `String p);
                     ("commits", `Int c);
                     ("commit_fraction", `Float (float c /. float total_commits));
                   ])
               top_contention) );
      ]
  in
  let promise_seams_json =
    `Assoc
      [
        ("cross_boundary_strong_pairs", `Int (List.length cross_strong));
        ("prod_cross_boundary_pairs", `Int (List.length prod_cross));
        ("test_coupled_cross_pairs", `Int (List.length test_cross));
        ("prod_with_direct_import", `Int (List.length prod_imported));
        ("unimported_candidate_seams", `Int (List.length prod_unimported));
        ("unimported_without_group_import", `Int (List.length prod_no_group_edge));
        ( "unimported_fraction",
          `Float (float (List.length prod_unimported) /. float (max 1 (List.length prod_cross))) );
        ("top_seams", `List top_seams);
      ]
  in
  { file_sizes = g.file_sizes; structure_json; promise_seams_json }
