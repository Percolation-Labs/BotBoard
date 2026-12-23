exception Invalid = Experiment_types.Invalid

let analyze_local = Experiment.analyze_local
let clone = Experiment.clone

let simulate_map ?(revision = "HEAD") ~modules root =
  if modules = [] then raise (Invalid "Candidate modules map must not be empty");
  let payload =
    `Assoc
      [
        ( "modules",
          `Assoc
            (List.map
               (fun (name, paths) ->
                 (name, `List (List.map (fun p -> `String p) paths)))
               modules) );
      ]
  in
  let path = Filename.temp_file "bb-sim-map-" ".json" in
  let write () =
    let oc = open_out_bin path in
    Fun.protect
      ~finally:(fun () -> close_out_noerr oc)
      (fun () -> output_string oc (Yojson.Safe.to_string payload))
  in
  write ();
  Lwt.finalize
    (fun () -> Experiment.analyze_local ~revision ~map_file:path root)
    (fun () ->
      (try Sys.remove path with Sys_error _ -> ());
      Lwt.return_unit)
