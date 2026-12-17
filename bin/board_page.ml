let output ?(trim = true) args =
  let value = Botboard.Process.output args in
  if trim then String.trim value else value

let absolute path = if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path

let write_new path html =
  let fd = Unix.openfile path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL ] 0o600 in
  let channel = Unix.out_channel_of_descr fd in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () ->
      output_string channel html;
      flush channel)

let cache html =
  let path = output [ "git"; "rev-parse"; "--git-path"; "botboard-view.html" ] |> absolute in
  let temporary = Filename.temp_file ~temp_dir:(Filename.dirname path) ".bb-view-" ".html" in
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists temporary then Sys.remove temporary)
    (fun () ->
      let channel = open_out_bin temporary in
      Fun.protect
        ~finally:(fun () -> close_out_noerr channel)
        (fun () ->
          output_string channel html;
          flush channel);
      Unix.rename temporary path);
  path

let open_browser path =
  let opener = if output [ "uname"; "-s" ] = "Darwin" then "open" else "xdg-open" in
  try
    let result = Botboard.Process.run [ opener; path ] in
    if not (Botboard.Process.succeeded result) then
      Botboard.Fault.io (Botboard.Process.diagnostic result)
  with Botboard.Fault.E (Botboard.Fault.Io reason) ->
    Botboard.Fault.io
      ("HTML saved at " ^ path ^ "; browser launch failed: " ^ reason ^ ". Open the file manually.")

let timestamp () =
  let t = Unix.gmtime (Unix.time ()) in
  Printf.sprintf "%04d-%02d-%02d %02d:%02d:%02d UTC" (1900 + t.Unix.tm_year) (1 + t.Unix.tm_mon)
    t.Unix.tm_mday t.Unix.tm_hour t.Unix.tm_min t.Unix.tm_sec

let with_instructions snapshot =
  let open Board_markup in
  let enrich project =
    let tree = value "bundle" project in
    let files =
      output ~trim:false [ "git"; "ls-tree"; "--full-tree"; "-rz"; "--name-only"; tree ]
      |> String.split_on_char '\000'
    in
    let contents =
      List.filter (fun path -> path <> "") files
      |> List.map (fun path ->
          `Assoc
            [
              ("path", `String path);
              ("content", `String (output ~trim:false [ "git"; "show"; tree ^ ":" ^ path ]));
            ])
    in
    match project with
    | `Assoc fields -> `Assoc (("instruction_files", `List contents) :: fields)
    | _ -> project
  in
  match snapshot with
  | `Assoc fields ->
      let state = get "state" snapshot in
      let state =
        match state with
        | `Assoc fields ->
            `Assoc
              (List.map
                 (fun (k, v) ->
                   if k = "projects" then (k, `List (List.map enrich (list v))) else (k, v))
                 fields)
        | _ -> state
      in
      `Assoc (List.map (fun (k, v) -> (k, if k = "state" then state else v)) fields)
  | _ -> snapshot

let run args =
  let request =
    match args with
    | [ "board"; "open" ] -> Some None
    | [ "board"; "export"; path ] -> Some (Some path)
    | _ -> None
  in
  match request with
  | None -> None
  | Some destination ->
      let snapshot =
        Botboard.Response.json (Botboard.Response.Snapshot (Botboard.Client.snapshot ()))
      in
      let html = Board_html.render ~generated_at:(timestamp ()) (with_instructions snapshot) in
      let path =
        match destination with
        | None -> cache html
        | Some path ->
            let path = absolute path in
            (try write_new path html
             with Unix.Unix_error (Unix.EEXIST, _, _) ->
               Botboard.Fault.conflict "Export destination exists; choose a new HTML filename");
            path
      in
      let opened = destination = None in
      if opened then open_browser path;
      Some
        (`Assoc
           [
             ("html", `String path);
             ("opened", `Bool opened);
             ("snapshot", `String "Run bb board open again to refresh from Git");
           ])
