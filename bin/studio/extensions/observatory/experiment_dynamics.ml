open Experiment_types

let median_float xs =
  let arr = Array.of_list xs in
  let n = Array.length arr in
  if n = 0 then 0.0
  else (
    Array.sort Float.compare arr;
    if n mod 2 = 1 then arr.(n / 2) else 0.5 *. (arr.((n / 2) - 1) +. arr.(n / 2)))

let percentile_float xs p =
  let arr = Array.of_list xs in
  let n = Array.length arr in
  if n = 0 then 0.0
  else (
    Array.sort Float.compare arr;
    arr.(min (n - 1) (max 0 (int_of_float (floor (p *. float (n - 1)))))))

let ols_slope pts =
  let n = float (List.length pts) in
  if n < 2.0 then 0.0
  else
    let sx = List.fold_left (fun a (x, _) -> a +. x) 0.0 pts in
    let sy = List.fold_left (fun a (_, y) -> a +. y) 0.0 pts in
    let mx = sx /. n and my = sy /. n in
    let num = List.fold_left (fun a (x, y) -> a +. ((x -. mx) *. (y -. my))) 0.0 pts in
    let den = List.fold_left (fun a (x, _) -> a +. ((x -. mx) *. (x -. mx))) 0.0 pts in
    if den <= 1e-12 then 0.0 else num /. den

let commit_groups classify c =
  List.filter_map classify c.files |> List.sort_uniq String.compare

let commit_lines c =
  List.fold_left (fun acc st -> acc + st.added + st.deleted) 0 c.stats

let commit_bytes file_sizes c =
  List.fold_left
    (fun acc f -> acc + snd (Option.value ~default:(0, 0) (Hashtbl.find_opt file_sizes f)))
    0 (List.sort_uniq String.compare c.files)

let aging_report ~classify ~file_sizes ~usable =
  let n = List.length usable in
  let total_repo_bytes = max 1 (Hashtbl.fold (fun _ (_, b) acc -> acc + b) file_sizes 0) in
  let epoch_count = if n < 10 then 1 else min 8 (max 2 (n / 15)) in
  let chunk_size = max 1 ((n + epoch_count - 1) / epoch_count) in
  let seen_files = Hashtbl.create 512 and cum_loc = ref 1 in
  let rec split idx acc = function
    | [] -> List.rev acc
    | rest ->
        let batch = List.take chunk_size rest in
        let rem =
          if List.length rest <= chunk_size then []
          else List.filteri (fun i _ -> i >= chunk_size) rest
        in
        split (idx + 1) ((idx, batch) :: acc) rem
  in
  let loc_pts = ref [] and grp_pts = ref [] in
  let rows =
    List.map
      (fun (idx, batch) ->
        let lines_l = ref [] and files_l = ref [] and groups_l = ref [] in
        let ctx_s = ref [] and local_n = ref 0 and class_n = ref 0 in
        List.iter
          (fun c ->
            List.iter
              (fun st ->
                Hashtbl.replace seen_files st.path ();
                cum_loc := max 1 (!cum_loc + st.added - st.deleted))
              c.stats;
            lines_l := float (commit_lines c) :: !lines_l;
            files_l := float (List.length c.files) :: !files_l;
            let gs = commit_groups classify c in
            groups_l := float (List.length gs) :: !groups_l;
            if gs <> [] then (incr class_n; if List.length gs = 1 then incr local_n);
            ctx_s := (float (commit_bytes file_sizes c) /. float total_repo_bytes) :: !ctx_s)
          batch;
        let med_lines = median_float !lines_l in
        let mean_groups = List.fold_left ( +. ) 0.0 !groups_l /. float (max 1 (List.length batch)) in
        let log_size = log (float (max 10 !cum_loc)) in
        loc_pts := (log_size, med_lines) :: !loc_pts;
        grp_pts := (log_size, mean_groups) :: !grp_pts;
        let first_date = match batch with c :: _ -> c.date | [] -> "" in
        let last_date = match List.rev batch with c :: _ -> c.date | [] -> "" in
        `Assoc
          [
            ("epoch", `Int idx);
            ("commits", `Int (List.length batch));
            ("start_date", `String first_date);
            ("end_date", `String last_date);
            ("cumulative_files", `Int (Hashtbl.length seen_files));
            ("cumulative_net_loc", `Int !cum_loc);
            ("median_lines_changed", `Float med_lines);
            ("p90_lines_changed", `Float (percentile_float !lines_l 0.9));
            ("median_files_changed", `Float (median_float !files_l));
            ("mean_groups_touched", `Float mean_groups);
            ("local_fraction", `Float (float !local_n /. float (max 1 !class_n)));
            ("p90_context_byte_share", `Float (percentile_float !ctx_s 0.9));
          ])
      (split 1 [] usable)
  in
  let all_ctx = List.map (fun c -> float (commit_bytes file_sizes c) /. float total_repo_bytes) usable in
  `Assoc
    [
      ("epoch_count", `Int (List.length rows));
      ("h1_median_lines_vs_log_loc_slope", `Float (ols_slope !loc_pts));
      ("h1_mean_groups_vs_log_loc_slope", `Float (ols_slope !grp_pts));
      ("h2_overall_p90_context_byte_share", `Float (percentile_float all_ctx 0.9));
      ("epochs", `List rows);
    ]

let interface_report ~classify ~paths ~usable =
  let iface_files = List.filter Experiment_boundaries.is_interface_file paths |> List.length in
  let total_files = max 1 (List.length paths) in
  let iface_touches = ref 0 and total_touches = ref 0 in
  let iface_commits = ref 0 and impl_commits = ref 0 in
  let iface_files_sum = ref 0 and impl_files_sum = ref 0 in
  let iface_cross = ref 0 and impl_cross = ref 0 in
  List.iter
    (fun c ->
      let has_iface = List.exists Experiment_boundaries.is_interface_file c.files in
      let ic = List.filter Experiment_boundaries.is_interface_file c.files |> List.length in
      iface_touches := !iface_touches + ic;
      total_touches := !total_touches + List.length c.files;
      let cross = List.length (commit_groups classify c) >= 2 in
      if has_iface then (
        incr iface_commits;
        iface_files_sum := !iface_files_sum + List.length c.files;
        if cross then incr iface_cross)
      else (
        incr impl_commits;
        impl_files_sum := !impl_files_sum + List.length c.files;
        if cross then incr impl_cross))
    usable;
  let repo_share = float iface_files /. float total_files in
  let touch_share = float !iface_touches /. float (max 1 !total_touches) in
  let iface_mean = float !iface_files_sum /. float (max 1 !iface_commits) in
  let impl_mean = float !impl_files_sum /. float (max 1 !impl_commits) in
  `Assoc
    [
      ("interface_files", `Int iface_files);
      ("interface_repo_share", `Float repo_share);
      ("interface_touch_share", `Float touch_share);
      ("interface_churn_ratio", `Float (if repo_share > 0.0 then touch_share /. repo_share else 0.0));
      ("interface_commits", `Int !iface_commits);
      ("impl_only_commits", `Int !impl_commits);
      ("interface_commit_mean_files", `Float iface_mean);
      ("impl_commit_mean_files", `Float impl_mean);
      ("interface_fanout_multiplier", `Float (if impl_mean > 0.0 then iface_mean /. impl_mean else 0.0));
      ("interface_cross_boundary_rate", `Float (float !iface_cross /. float (max 1 !iface_commits)));
      ("impl_cross_boundary_rate", `Float (float !impl_cross /. float (max 1 !impl_commits)));
    ]

let is_repair_subject s =
  let l = String.lowercase_ascii s in
  List.exists (fun p -> String.starts_with ~prefix:p l) [ "fix"; "revert"; "bugfix"; "hotfix" ]

let antifragility_report ~classify ~usable =
  let arr = Array.of_list usable in
  let n = Array.length arr and half = Array.length arr / 2 in
  let last_seen = Hashtbl.create 1024 and surf_leaks = Hashtbl.create 64 in
  let early_r = ref 0 and early_l = ref 0 and early_h = ref [] in
  let late_r = ref 0 and late_l = ref 0 and late_h = ref [] in
  let all_c = ref [] and all_h = ref [] in
  for i = 0 to n - 1 do
    let c = arr.(i) in
    let gs = commit_groups classify c in
    let cross = List.length gs >= 2 in
    if is_repair_subject c.subject && gs <> [] then (
      let nearest =
        List.fold_left
          (fun best f ->
            match Hashtbl.find_opt last_seen f with
            | Some (j, ts) when i - j <= 100 -> (
                match best with
                | None -> Some (i - j, max 0 (c.timestamp - ts))
                | Some (bd, _) when i - j < bd -> Some (i - j, max 0 (c.timestamp - ts))
                | _ -> best)
            | _ -> best)
          None c.files
      in
      let exp_h =
        match nearest with
        | Some (dc, dt) ->
            let h = float dt /. 3600.0 in
            all_c := float dc :: !all_c;
            all_h := h :: !all_h;
            Some h
        | None -> None
      in
      if i < half then (incr early_r; if cross then incr early_l; Option.iter (fun h -> early_h := h :: !early_h) exp_h)
      else (incr late_r; if cross then incr late_l; Option.iter (fun h -> late_h := h :: !late_h) exp_h);
      if cross then
        List.iter (fun g -> Hashtbl.replace surf_leaks g (1 + Option.value ~default:0 (Hashtbl.find_opt surf_leaks g))) gs);
    List.iter (fun f -> Hashtbl.replace last_seen f (i, c.timestamp)) c.files
  done;
  let early_rate = float !early_l /. float (max 1 !early_r) in
  let late_rate = float !late_l /. float (max 1 !late_r) in
  let early_med = median_float !early_h and late_med = median_float !late_h in
  let top_leaking =
    Hashtbl.fold (fun g c acc -> (g, c) :: acc) surf_leaks []
    |> List.sort (fun (_, a) (_, b) -> compare b a)
    |> List.take 10
    |> List.map (fun (g, c) -> `Assoc [ ("surface", `String g); ("cross_boundary_repairs", `Int c) ])
  in
  `Assoc
    [
      ("repair_commits_observed", `Int (!early_r + !late_r));
      ("matched_exposure_windows", `Int (List.length !all_c));
      ("median_exposure_commits", `Float (median_float !all_c));
      ("median_exposure_hours", `Float (median_float !all_h));
      ("early_half_leak_rate", `Float early_rate);
      ("late_half_leak_rate", `Float late_rate);
      ("leak_rate_delta", `Float (late_rate -. early_rate));
      ("early_half_median_exposure_hours", `Float early_med);
      ("late_half_median_exposure_hours", `Float late_med);
      ("exposure_hours_delta", `Float (late_med -. early_med));
      ("top_leaking_surfaces", `List top_leaking);
    ]
