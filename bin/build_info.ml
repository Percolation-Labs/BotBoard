let executable name =
  if String.contains name '/' then Unix.realpath name
  else
    let paths = Option.value (Sys.getenv_opt "PATH") ~default:"" |> String.split_on_char ':' in
    match
      List.find_opt
        (fun dir ->
          let path = Filename.concat (if dir = "" then "." else dir) name in
          try
            Unix.access path [ Unix.X_OK ];
            true
          with _ -> false)
        paths
    with
    | Some dir -> Unix.realpath (Filename.concat (if dir = "" then "." else dir) name)
    | None -> Botboard.Fault.invalid ("Cannot locate executable " ^ name)

let report = function
  | [ "--version" ] ->
      let digest = Digest.to_hex (Digest.file (executable Sys.executable_name)) in
      Printf.printf "bb %s (build %s)\n" Botboard.version (String.sub digest 0 12);
      true
  | [ "--build-info" ] ->
      let path = executable Sys.executable_name in
      Printf.printf "bb %s\nexecutable: %s\nexecutable digest: %s\n" Botboard.version path
        (Digest.to_hex (Digest.file path));
      true
  | _ -> false
