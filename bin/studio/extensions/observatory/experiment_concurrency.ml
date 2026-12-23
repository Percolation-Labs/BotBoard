open Experiment_types

let prepare classify ~prod_only usable =
  usable
  |> List.filter_map (fun c ->
         let files =
           c.files
           |> List.filter (fun f -> (not prod_only) || not (Experiment_imports.is_test_file f))
           |> List.sort_uniq String.compare
         in
         if files = [] then None
         else
           let groups = List.filter_map classify files |> List.sort_uniq String.compare in
           let iface = List.exists Experiment_boundaries.is_interface_file files in
           Some (files, groups, iface))
  |> Array.of_list

let simulate prepared record_w5 w =
  let n = Array.length prepared in
  let batches = n / w in
  if batches = 0 then
    `Assoc
      [
        ("width", `Int w);
        ("batches", `Int 0);
        ("commits_evaluated", `Int 0);
        ("file_disjoint_fraction", `Float 0.0);
        ("surface_disjoint_fraction", `Float 0.0);
        ("optimistic_edge_safe_fraction", `Float 0.0);
      ]
  else
    let f_ok = ref 0 and s_ok = ref 0 and opt_ok = ref 0 and eval = batches * w in
    for b = 0 to batches - 1 do
      let f_freq = Hashtbl.create 32 and g_freq = Hashtbl.create 16 in
      for k = 0 to w - 1 do
        let files, groups, _ = prepared.((b * w) + k) in
        List.iter (fun f -> Hashtbl.replace f_freq f (1 + Option.value ~default:0 (Hashtbl.find_opt f_freq f))) files;
        List.iter (fun g -> Hashtbl.replace g_freq g (1 + Option.value ~default:0 (Hashtbl.find_opt g_freq g))) groups
      done;
      if w = 5 then record_w5 f_freq g_freq;
      for k = 0 to w - 1 do
        let files, groups, iface = prepared.((b * w) + k) in
        let f_disj = List.for_all (fun f -> Option.value ~default:0 (Hashtbl.find_opt f_freq f) <= 1) files in
        let s_disj = groups <> [] && List.for_all (fun g -> Option.value ~default:0 (Hashtbl.find_opt g_freq g) <= 1) groups in
        if f_disj then incr f_ok;
        if s_disj then incr s_ok;
        if f_disj && not iface then incr opt_ok
      done
    done;
    `Assoc
      [
        ("width", `Int w);
        ("batches", `Int batches);
        ("commits_evaluated", `Int eval);
        ("file_disjoint_fraction", `Float (float !f_ok /. float eval));
        ("surface_disjoint_fraction", `Float (float !s_ok /. float eval));
        ("optimistic_edge_safe_fraction", `Float (float !opt_ok /. float eval));
      ]

let report ~classify ~usable =
  let all_prep = prepare classify ~prod_only:false usable in
  let prod_prep = prepare classify ~prod_only:true usable in
  let file_coll = Hashtbl.create 256 and surf_coll = Hashtbl.create 64 in
  let prod_file_coll = Hashtbl.create 256 and prod_surf_coll = Hashtbl.create 64 in
  let rec_tbl ft gt f_freq g_freq =
    Hashtbl.iter (fun f c -> if c > 1 then Hashtbl.replace ft f (c - 1 + Option.value ~default:0 (Hashtbl.find_opt ft f))) f_freq;
    Hashtbl.iter (fun g c -> if c > 1 then Hashtbl.replace gt g (c - 1 + Option.value ~default:0 (Hashtbl.find_opt gt g))) g_freq
  in
  let widths = List.map (simulate all_prep (rec_tbl file_coll surf_coll)) [ 2; 5; 10; 20 ] in
  let prod_widths = List.map (simulate prod_prep (rec_tbl prod_file_coll prod_surf_coll)) [ 2; 5; 10; 20 ] in
  let top_list key tbl =
    Hashtbl.fold (fun k c acc -> (k, c) :: acc) tbl []
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take 10
    |> List.map (fun (k, c) -> `Assoc [ (key, `String k); ("collisions_at_w5", `Int c) ])
  in
  let file_counts = List.map (fun c -> float (List.length c.files)) usable in
  `Assoc
    [
      ("median_files_per_commit", `Float (Experiment_dynamics.median_float file_counts));
      ("p90_files_per_commit", `Float (Experiment_dynamics.percentile_float file_counts 0.9));
      ("widths", `List widths);
      ("prod_only_widths", `List prod_widths);
      ("top_collision_files_w5", `List (top_list "path" file_coll));
      ("top_collision_surfaces_w5", `List (top_list "surface" surf_coll));
      ("prod_top_collision_files_w5", `List (top_list "path" prod_file_coll));
      ("prod_top_collision_surfaces_w5", `List (top_list "surface" prod_surf_coll));
    ]
