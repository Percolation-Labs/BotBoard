type window = {
  observed : int;
  local : int;
  crossing : int;
  unmapped : int;
}

let empty = { observed = 0; local = 0; crossing = 0; unmapped = 0 }

let group packages path =
  if packages = [] then Some (Experiment_history.dir path)
  else Experiment_analysis.package_for packages path

let measure packages commits =
  List.fold_left
    (fun total commit ->
      let assigned = List.filter_map (group packages) commit.Experiment_types.files in
      let unassigned = List.length commit.files - List.length assigned in
      let groups = List.sort_uniq String.compare assigned in
      let row =
        match (groups, unassigned) with
        | [], _ -> { empty with observed = 1; unmapped = 1 }
        | [ _ ], 0 -> { empty with observed = 1; local = 1 }
        | _ :: _ :: _, 0 -> { empty with observed = 1; crossing = 1 }
        | _ -> { empty with observed = 1; unmapped = 1 }
      in
      {
        observed = total.observed + row.observed;
        local = total.local + row.local;
        crossing = total.crossing + row.crossing;
        unmapped = total.unmapped + row.unmapped;
      })
    empty commits

let json value =
  let classified = value.local + value.crossing in
  `Assoc
    [
      ("commits", `Int value.observed);
      ("local", `Int value.local);
      ("cross_boundary", `Int value.crossing);
      ("unmapped", `Int value.unmapped);
      ( "local_fraction",
        `Float (float value.local /. float (max 1 classified)) );
      ("classified", `Int classified);
    ]

let report ~packages ~train ~future =
  `Assoc
    [
      ("basis", `String "source commit containment proxy for H3");
      ("training", json (measure packages train));
      ("holdout", json (measure packages future));
    ]
