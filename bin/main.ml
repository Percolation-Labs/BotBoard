let standard (config : Cli_output.options) command =
  let handlers =
    [
      Botboard.Check_run.run ~operation:config.operation;
      Botboard.Plan_commands.run ~operation:config.operation;
      Botboard.Ci_commands.run ~operation:config.operation;
      Botboard.Card_listing.run;
      Botboard.Project_setup.run ~operation:config.operation;
      Board_page.run;
      Botboard.Guard.run ~multiline:(config.output <> Cli_output.Json);
      Botboard.Plan_audit.run;
    ]
  in
  let rec dispatch = function
    | [] -> Botboard.Client.run ~operation:config.operation command
    | handler :: rest -> (
        match handler command with Some result -> result | None -> dispatch rest)
  in
  dispatch handlers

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
  (try
     if (Unix.lstat path).Unix.st_kind <> Unix.S_REG then
       Botboard.Fault.invalid ".studio-log must be a regular file"
   with Unix.Unix_error (Unix.ENOENT, _, _) -> ());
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

let spawn_detached program argv =
  let devnull = Unix.openfile "/dev/null" [ Unix.O_RDWR ] 0 in
  Fun.protect
    ~finally:(fun () -> Unix.close devnull)
    (fun () -> Unix.create_process program argv devnull devnull devnull)

let studio_listening port =
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Fun.protect
    ~finally:(fun () -> Unix.close socket)
    (fun () ->
      try
        Unix.connect socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
        true
      with Unix.Unix_error _ -> false)

let await_studio port pid =
  let rec poll remaining =
    match Unix.waitpid [ Unix.WNOHANG ] pid with
    | 0, _ ->
        if studio_listening port then ()
        else if remaining <= 0 then
          Botboard.Fault.io
            (Printf.sprintf
               "Studio did not become ready on port %d; check .studio-log or ensure HEAD has a \
                commit"
               port)
        else (
          Unix.sleepf 0.025;
          poll (remaining - 1))
    | _, Unix.WEXITED code ->
        Botboard.Fault.io
          (Printf.sprintf "Studio failed to start (exit %d); ensure HEAD has a commit and retry"
             code)
    | _, (Unix.WSIGNALED _ | Unix.WSTOPPED _) ->
        Botboard.Fault.io "Studio terminated unexpectedly during startup"
  in
  poll 160

let open_browser url =
  let program =
    if Sys.os_type = "Unix" && Sys.file_exists "/usr/bin/open" then "/usr/bin/open" else "xdg-open"
  in
  try ignore (spawn_detached program [| program; url |]) with _ -> ()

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
    let executable = Build_info.executable Sys.executable_name in
    let resources = studio_root executable in
    let server = Filename.concat resources "server/main" in
    let assets = Filename.concat resources "dist" in
    if not (Sys.file_exists server && Sys.file_exists assets) then
      Botboard.Fault.invalid "Studio is missing from this bb install. Reinstall the package.";
    let url = studio_url port in
    let no_open = List.mem "--no-open" args in
    Botboard.Project_setup.ensure_local_excludes ();
    match studio_running root with
    | Some running -> existing_studio args port running
    | None ->
        check_studio_port port;
        Unix.putenv "BB_BIN" executable;
        let pid =
          spawn_detached server
            [| server; "--root"; root; "--port"; string_of_int port; "--assets"; assets |]
        in
        await_studio port pid;
        if not no_open then open_browser url;
        print_endline ("Starting BotBoard Studio at " ^ url);
        flush stdout;
        0

let run_command (config : Cli_output.options) args =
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
      Cli_output.result config ~command result;
      0

let run args =
  let config, args = Cli_output.parse args in
  match args with
  | "studio" :: tail -> launch_studio tail
  | _ -> (
      if args = [] then Coordinator.notify ();
      match Commands.help args with
      | Some help ->
          Cli_output.help config help;
          0
      | None -> if Build_info.report args then 0 else run_command config args)

let () =
  let args = List.tl (Array.to_list Sys.argv) in
  exit (Cli_output.protect args (fun () -> run args))
