open Lwt.Syntax

let option name fallback args =
  let rec find = function
    | key :: value :: _ when key = name -> value
    | _ :: rest -> find rest
    | [] -> fallback
  in find args

let project_id () =
  let candidate =
    try In_channel.with_open_text ".botboard/project-id" In_channel.input_all |> String.trim
    with _ -> Filename.basename (Sys.getcwd ())
  in
  let valid = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '_' | '-' -> true | _ -> false in
  let fallback =
    Filename.basename (Sys.getcwd ()) |> String.map (fun c -> if valid c then c else '-')
  in
  let fallback =
    if fallback = "" then "project"
    else String.sub fallback 0 (min 64 (String.length fallback))
  in
  if candidate <> "" && String.length candidate <= 64 && String.for_all valid candidate then
    candidate
  else fallback

let ensure_git_excludes () =
  try
    let exclude = Lwt_main.run (Repository.git [ "rev-parse"; "--git-path"; "info/exclude" ]) |> String.trim in
    if exclude <> "" then (
      let dir = Filename.dirname exclude in
      if not (Sys.file_exists dir) then Unix.mkdir dir 0o755;
      let existing =
        if Sys.file_exists exclude then In_channel.with_open_bin exclude In_channel.input_all
        else ""
      in
      let lines = String.split_on_char '\n' existing |> List.map String.trim in
      let missing =
        List.filter
          (fun entry -> not (List.mem entry lines))
          [ "/.studio-log"; "/.studio-token"; "/.studio-cache.json" ]
      in
      if missing <> [] then (
        let prefix = if existing = "" || String.ends_with ~suffix:"\n" existing then "" else "\n" in
        let ch = open_out_gen [ Open_wronly; Open_creat; Open_append; Open_binary ] 0o644 exclude in
        Fun.protect ~finally:(fun () -> close_out_noerr ch) (fun () ->
          output_string ch (prefix ^ String.concat "\n" missing ^ "\n"))))
  with _ -> ()

let secret () =
  let token =
    In_channel.with_open_bin "/dev/urandom" (fun ic ->
        really_input_string ic 32 |> String.to_seq
        |> Seq.map (fun c -> Printf.sprintf "%02x" (Char.code c))
        |> List.of_seq |> String.concat "")
  in
  let path = ".studio-token" in
  let tmp, out =
    Filename.open_temp_file ~temp_dir:"." ".studio-token-" ".tmp"
  in
  output_string out token;
  close_out out;
  Unix.rename tmp path;
  token

let rec watch s =
  let* () = Lwt_unix.sleep 5. in
  let* () =
    Lwt.catch
      (fun () -> Session.refresh s)
      (fun e ->
        prerr_endline (Printexc.to_string e);
        Lwt.return_unit)
  in
  watch s

let () =
  let args = Array.to_list Sys.argv |> List.tl in
  (match args with
  | "--analyze" :: target :: rest ->
      let revision = option "--revision" "HEAD" rest in
      let refresh = List.mem "--refresh" rest in
      let map_file =
        let m = option "--map" "" rest in
        if m = "" then None else Some m
      in
      let report =
        Lwt_main.run
          (if String.starts_with ~prefix:"https://" target then
             Studio_observatory.clone ~refresh ?map_file target
           else Studio_observatory.analyze_local ~revision ?map_file target)
      in
      print_endline (Yojson.Safe.pretty_to_string report);
      exit 0
  | _ -> ());
  let root = option "--root" (Sys.getcwd ()) args in
  let port = try option "--port" "7340" args |> int_of_string with _ -> failwith "Invalid port" in
  let assets = option "--assets" "dist" args in
  if port < 1024 || port > 65535 then failwith "Port must be between 1024 and 65535";
  Unix.chdir root;
  Http.configure ~port ~assets;
  Mcp.configure ~assets;
  if Sys.argv = [|Sys.argv.(0); "--check"|] then (
    let entries = Mcp.definitions () in
    let dispatch = Mcp.dispatcher (Session.create ~project:(project_id ()) ()) entries in
    let ping = Yojson.Safe.from_string {|{"jsonrpc":"2.0","id":1,"method":"tools/list"}|} in
    let response = Lwt_main.run (dispatch ping) |> Option.get in
    let open Yojson.Safe.Util in
    Printf.printf "%d MCP tools\n" (List.length (response |> member "result" |> member "tools" |> to_list));
    exit 0);
  ensure_git_excludes ();
  (try
     if (Unix.lstat ".studio-log").Unix.st_kind <> Unix.S_REG then
       failwith ".studio-log must be a regular file"
   with Unix.Unix_error (Unix.ENOENT, _, _) -> ());
  let lock =
    Unix.openfile ".studio-log" [ Unix.O_CREAT; Unix.O_WRONLY ] 0o600
  in
  (try Unix.lockf lock Unix.F_TLOCK 0
   with Unix.Unix_error _ ->
     failwith "Studio already running for this project");
  let s = Session.create ~project:(project_id ()) () in
  Lwt_main.run (Session.refresh s);
  let entries = Mcp.definitions () in
  let token = secret () in
  let address = string_of_int port ^ "\n" in
  Unix.ftruncate lock 0;
  if Unix.write_substring lock address 0 (String.length address) <> String.length address then
    failwith "Could not record Studio port";
  Lwt.async (fun () -> watch s);
  Dream.run ~interface:"127.0.0.1" ~port
    (Http.protect token (Http.router s (Mcp.endpoint s token entries)))
