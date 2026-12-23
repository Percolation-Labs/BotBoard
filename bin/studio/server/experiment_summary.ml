open Yojson.Safe.Util

let strings rows = `List (List.map (fun value -> `String value) rows)

let report ~root ~commits ~usable ~no_source ~large ~labelled ~paths ~packages
    ~classify ~boundary_basis ~dependency_basis ~cutoff ~train ~future
    ~structure_info ~latent_surfaces ~hunk_rework =
  let measures =
    Experiment_analysis.model_predictions packages classify paths train future
    |> to_assoc
  in
  let strong = List.assoc "strong" measures
  and cross = List.assoc "cross" measures
  and classified = List.assoc "classified" measures
  and unmapped = List.assoc "unmapped" measures in
  let classified_count = to_int classified
  and cross_count = to_int cross in
  let latest =
    match List.rev commits with
    | commit :: _ -> commit.Experiment_types.sha
    | [] -> ""
  in
  let file_sizes = structure_info.Experiment_structure.file_sizes in
  let structure = structure_info.Experiment_structure.structure_json in
  let promise_seams = structure_info.Experiment_structure.promise_seams_json in
  let aging = Experiment_dynamics.aging_report ~classify ~file_sizes ~usable in
  let interfaces = Experiment_dynamics.interface_report ~classify ~paths ~usable in
  let concurrency = Experiment_concurrency.report ~classify ~usable in
  let antifragility = Experiment_dynamics.antifragility_report ~classify ~usable in
  let test_taxonomy = Experiment_tests.report ~root ~paths ~usable in
  let recommendations =
    Experiment_advisor.advise ~structure ~promise_seams ~latent_surfaces
      ~concurrency ~interfaces ~test_taxonomy
  in
  `Assoc
    [
      ("repository", `String (Filename.basename root));
      ("head", `String latest);
      ("commits", `Int (List.length commits));
      ("commits_used", `Int (List.length usable));
      ("excluded_commits", `Int (List.length commits - List.length usable));
      ( "excluded_by_rule",
        `Assoc
          [
            ("no_source_files", `Int no_source);
            ("more_than_40_source_paths", `Int large);
            ("noise_subject", `Int labelled);
          ] );
      ("source_files", `Int (List.length paths));
      ("boundary_groups", `Int (List.length packages));
      ("strong_pairs", strong);
      ("cross_directory_pairs", cross);
      ("classified_boundary_pairs", classified);
      ("unmapped_boundary_pairs", unmapped);
      ("boundary_basis", `String boundary_basis);
      ("dependency_basis", `String dependency_basis);
      ("boundary_gap", `Float (float cross_count /. float (max 1 classified_count)));
      ("cochange_hotspots", List.assoc "hotspots" measures);
      ("future_pair_count", List.assoc "future_pairs" measures);
      ("prediction", List.assoc "predictions" measures);
      ("fix_proxy", List.assoc "fix_proxy" measures);
      ("change_locality", Experiment_locality.report ~classify ~train ~future);
      ("structure", structure);
      ("promise_seams", promise_seams);
      ("latent_surfaces", latent_surfaces);
      ("aging", aging);
      ("interfaces", interfaces);
      ("concurrency", concurrency);
      ("antifragility", antifragility);
      ("hunk_rework", hunk_rework);
      ("test_taxonomy", test_taxonomy);
      ("recommendations", recommendations);
      ("board_observability", `List []);
      ( "noise_rules",
        strings
          [
            "exclude non-source and generated/vendor paths";
            "exclude commits touching more than 40 source paths";
            "exclude formatting, generated, vendor and rename subjects";
          ] );
      ( "sample_window",
        `String
          (Printf.sprintf "train before %s; six-month holdout after cutoff"
             cutoff) );
      ("packages", strings (List.map (fun (name, _, _) -> name) packages));
    ]
