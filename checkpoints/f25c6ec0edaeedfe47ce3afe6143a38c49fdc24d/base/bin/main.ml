type output = Auto | Json | Pretty
type options = { output : output; color : Terminal.color; operation : string option }

let defaults = { output = Auto; color = Terminal.Auto; operation = None }

let rec options config = function
  | "--json" :: rest -> options { config with output = Json } rest
  | "--pretty" :: rest -> options { config with output = Pretty } rest
  | "--operation" :: id :: rest ->
      Botboard.Domain.id id;
      options { config with operation = Some id } rest
  | "--color" :: mode :: rest ->
      let color =
        match mode with
        | "auto" -> Terminal.Auto
        | "always" -> Terminal.Always
        | "never" -> Terminal.Never
        | _ -> Botboard.Fault.invalid "Colour must be auto, always or never"
      in
      options { config with color } rest
  | ("--color" | "--operation") :: [] -> Botboard.Fault.invalid "Missing option value"
  | args -> (config, args)

let standard config command =
  match Botboard.Project_setup.run ~operation:config.operation command with
  | Some result -> result
  | None -> (
      match Board_page.run command with
      | Some result -> result
      | None -> (
          match Botboard.Guard.run command with
          | Some result -> result
          | None -> Botboard.Client.run ~operation:config.operation command))

let program_path name =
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

let studio_root executable =
  match Sys.getenv_opt "BOTBOARD_STUDIO_HOME" with
  | Some path -> Unix.realpath path
  | None ->
      let slot = Filename.dirname executable |> Filename.dirname in
      Filename.concat slot "share/botboard/studio"

let studio_port args =
  if List.length (List.filter (( = ) "--no-open") args) > 1 then
    Botboard.Fault.invalid "Use bb studio [--port 1024..65535] [--no-open]";
  match List.filter (( <> ) "--no-open") args with
  | [] -> 7340
  | [ "--port"; value ] -> (
      match int_of_string_opt value with
      | Some port when port >= 1024 && port <= 65535 -> port
      | _ -> Botboard.Fault.invalid "Studio port must be between 1024 and 65535")
  | _ -> Botboard.Fault.invalid "Use bb studio [--port 1024..65535] [--no-open]"

let studio_running root =
  let path = Filename.concat root ".studio-log" in
  let fd = Unix.openfile path [ Unix.O_CREAT; Unix.O_RDWR ] 0o600 in
  Fun.protect
    ~finally:(fun () -> Unix.close fd)
    (fun () ->
      try
        Unix.lockf fd Unix.F_TLOCK 0;
        Unix.lockf fd Unix.F_ULOCK 0;
        None
      with Unix.Unix_error ((Unix.EACCES | Unix.EAGAIN), _, _) -> (
        let buffer = Bytes.create 16 in
        let size = Unix.read fd buffer 0 16 in
        match int_of_string_opt (Bytes.sub_string buffer 0 size |> String.trim) with
        | Some port when port >= 1024 && port <= 65535 -> Some port
        | _ ->
            Botboard.Fault.invalid
              "Studio is running but its port is unavailable; stop it and launch again"))

let studio_url port = Printf.sprintf "http://127.0.0.1:%d/" port

let check_studio_port port =
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Fun.protect
    ~finally:(fun () -> Unix.close socket)
    (fun () ->
      Unix.setsockopt socket Unix.SO_REUSEADDR true;
      try Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port))
      with Unix.Unix_error (Unix.EADDRINUSE, _, _) ->
        Botboard.Fault.invalid
          (Printf.sprintf "Port %d is in use; choose bb studio --port PORT" port))

let open_browser url =
  let program =
    if Sys.os_type = "Unix" && Sys.file_exists "/usr/bin/open" then "/usr/bin/open" else "xdg-open"
  in
  try ignore (Unix.create_process program [| program; url |] Unix.stdin Unix.stdout Unix.stderr)
  with _ -> ()

let existing_studio args port running =
  let url = studio_url running in
  if List.mem "--port" args && port <> running then
    Botboard.Fault.invalid ("Studio is running at " ^ url ^ "; stop it before changing ports");
  if not (List.mem "--no-open" args) then open_browser url;
  Printf.printf "Studio is already running at %s\n" url;
  0

let launch_studio args =
  if args = [ "--help" ] || args = [ "-h" ] then (
    print_string
      (Option.value ~default:"bb studio [--port 1024..65535] [--no-open]\n"
         (Commands.help [ "studio" ]));
    0)
  else
    let port = studio_port args in
    let root = Botboard.Process.git_raw [ "rev-parse"; "--show-toplevel" ] |> String.trim in
    let executable = program_path Sys.executable_name in
    let resources = studio_root executable in
    let server = Filename.concat resources "server/main" in
    let assets = Filename.concat resources "dist" in
    if not (Sys.file_exists server && Sys.file_exists assets) then
      Botboard.Fault.invalid "Studio is missing from this bb install. Reinstall the package.";
    let url = studio_url port in
    let no_open = List.mem "--no-open" args in
    match studio_running root with
    | Some running -> existing_studio args port running
    | None ->
        check_studio_port port;
        Unix.putenv "BB_BIN" executable;
        ignore
          (Unix.create_process server
             [| server; "--root"; root; "--port"; string_of_int port; "--assets"; assets |]
             Unix.stdin Unix.stdout Unix.stderr);
        if not no_open then open_browser url;
        print_endline ("Starting BotBoard Studio at " ^ url);
        flush stdout;
        0

let run args =
  let config, args = options defaults args in
  match args with
  | "studio" :: tail -> launch_studio tail
  | _ -> (
      if args = [] then Coordinator.notify ();
      match Commands.help args with
      | Some help ->
          let color = Terminal.enabled config.color Unix.stdout in
          String.split_on_char '\n' help
          |> List.iter (fun line ->
              let heading = line <> "" && line.[0] <> ' ' in
              print_endline (Terminal.paint color (if heading then "1;34" else "0") line));
          0
      | None when args = [ "--version" ] ->
          print_endline ("bb " ^ Botboard.version);
          0
      | None when args = [ "--build-info" ] ->
          let executable = program_path Sys.executable_name in
          Printf.printf "bb %s\nexecutable: %s\nexecutable digest: %s\n" Botboard.version executable
            (Digest.to_hex (Digest.file executable));
          0
      | None -> (
          let command = Commands.normalize args in
          (match (command, config.operation) with
          | ("agent" :: "next" :: _ | "coordinator" :: _), Some _ ->
              Botboard.Fault.invalid "Local listeners do not accept --operation"
          | _ -> ());
          match Coordinator.run command with
          | Some result ->
              print_endline (Yojson.Basic.pretty_to_string result);
              0
          | None ->
              let result = standard config command in
              Coordinator.notify ();
              let pretty =
                match config.output with
                | Pretty -> true
                | Json -> false
                | Auto -> Unix.isatty Unix.stdout
              in
              if pretty then
                print_string
                  (Display.render
                     ~color:(Terminal.enabled config.color Unix.stdout)
                     ~command result)
              else print_endline (Yojson.Basic.pretty_to_string result);
              0))

let () =
  let args = List.tl (Array.to_list Sys.argv) in
  let color_mode =
    try (fst (options defaults args)).color with Botboard.Fault.E _ -> Terminal.Auto
  in
  let error code text =
    let color = Terminal.enabled color_mode Unix.stderr in
    prerr_endline (Terminal.paint color "31;1" "bb: " ^ Terminal.safe text);
    code
  in
  let code =
    try run args with
    | Botboard.Fault.E fault ->
        let code, text = Botboard.Fault.explain fault in
        error code text
    | Sys_error s -> error 4 s
    | Unix.Unix_error (e, fn, arg) -> error 4 (fn ^ " " ^ arg ^ ": " ^ Unix.error_message e)
  in
  exit code
