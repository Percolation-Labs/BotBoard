open Yojson.Safe.Util

let action ~kind ~priority ~target ~evidence ~recommendation =
  `Assoc
    [
      ("kind", `String kind);
      ("priority", `String priority);
      ("target", `String target);
      ("evidence", `String evidence);
      ("recommendation", `String recommendation);
    ]

let advise ~structure ~promise_seams ~latent_surfaces ~concurrency ~interfaces ~test_taxonomy =
  let recs = ref [] in
  let add r = recs := r :: !recs in
  (* 1. Optimistic-trunk bottleneck files at W=5 *)
  (match member "prod_top_collision_files_w5" concurrency with
  | `List (top :: _) ->
      let path = member "path" top |> to_string in
      let coll = member "collisions_at_w5" top |> to_int in
      if coll >= 5 then
        add
          (action ~kind:"split_collision_hub" ~priority:"high" ~target:path
             ~evidence:(Printf.sprintf "%d parallel collisions at W=5" coll)
             ~recommendation:
               "Split this high-contention hub behind narrow interfaces or per-feature sub-modules to unlock optimistic edge merges.")
  | _ -> ());
  (* 2. Unimported cross-boundary promise seams *)
  (match member "top_seams" promise_seams with
  | `List rows ->
      rows |> List.take 2
      |> List.iter (fun row ->
             let left = member "left" row |> to_string in
             let right = member "right" row |> to_string in
             let lg = member "left_group" row |> to_string in
             let rg = member "right_group" row |> to_string in
             let n = member "cochanges" row |> to_int in
             let grp_imp = member "group_imports_each_other" row |> to_bool in
             if n >= 5 then
               add
                 (action ~kind:"declare_promise"
                    ~priority:(if not grp_imp then "high" else "medium")
                    ~target:(left ^ " <-> " ^ right)
                    ~evidence:
                      (Printf.sprintf "%d cross-boundary co-changes (%s <-> %s, direct import: none, group import: %b)"
                         n lg rg grp_imp)
                    ~recommendation:
                      "Inspect this unwritten coupling and promote the shared invariant into an explicit contract or cross-surface history promise checker."))
  | _ -> ());
  (* 3. Modularity gap between declared and latent surfaces *)
  let q_gap = member "modularity_gap" latent_surfaces |> to_float in
  let q_decl = member "declared_modularity" latent_surfaces |> to_float in
  let q_lat = member "latent_modularity" latent_surfaces |> to_float in
  if q_gap >= 0.15 then
    add
      (action ~kind:"remap_or_refactor_surfaces" ~priority:"medium" ~target:"project_map"
         ~evidence:(Printf.sprintf "modularity gap %.3f (declared %.3f vs latent %.3f)" q_gap q_decl q_lat)
         ~recommendation:
           "Test a candidate surface map with --map: if declared modularity rises, remap boundaries; if it falls, split the underlying god-object first.");
  (* 4. Interface lease routing policy (H5) *)
  let fanout = member "interface_fanout_multiplier" interfaces |> to_float in
  if fanout >= 1.5 then
    add
      (action ~kind:"interface_lease_policy" ~priority:"medium" ~target:"interface_files"
         ~evidence:(Printf.sprintf "interface-touching commits fan out %.2fx wider than implementation-only commits" fanout)
         ~recommendation:
           "Allow implementation-only commits to merge optimistically at the edge while requiring a surface lease whenever interface files change.");
  (* 5. Structural 300-line cap & Touch Gini *)
  let gini = member "touch_gini" structure |> to_float in
  let over = member "oversized_file_count" structure |> to_int in
  if gini >= 0.60 && over > 0 then
    add
      (action ~kind:"bound_file_size_and_gini" ~priority:"medium" ~target:"oversized_files"
         ~evidence:(Printf.sprintf "touch Gini %.2f with %d files over 300 LOC" gini over)
         ~recommendation:
           "Decompose hot oversized files to bound agent context (H2) and reduce parallel collision concentration.");
  (* 6. Test-suite 2-cover pruning & missing relation/promise guards *)
  let cases = member "test_cases_scanned" test_taxonomy |> to_int in
  let red_frac = member "redundant_candidate_fraction" test_taxonomy |> to_float in
  let rel_frac =
    member "missing_guard_coverage" test_taxonomy |> member "relation_property_fraction" |> to_float
  in
  if cases >= 20 && red_frac >= 0.15 then
    add
      (action ~kind:"prune_tests_2cover" ~priority:"medium" ~target:"test_suite"
         ~evidence:(Printf.sprintf "%.1f%% of %d test cases flagged as static redundant candidates" (red_frac *. 100.0) cases)
         ~recommendation:
           "Run full-file 2-cover mutation subsumption (subsumption.py --max-mutants 0) to prune duplicate-kill tests safely without losing unseen fault coverage.");
  if cases >= 20 && rel_frac < 0.03 then
    add
      (action ~kind:"add_relation_promise_guards" ~priority:"high" ~target:"test_suite"
         ~evidence:(Printf.sprintf "only %.1f%% of %d test cases test relations, round-trips, or invariants" (rel_frac *. 100.0) cases)
         ~recommendation:
           "Replace duplicated example tests with round-trip, idempotency, and cross-surface history promise checkers.");
  `List (List.rev !recs)
