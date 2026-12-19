type result = { status : Unix.process_status; stdout : string; stderr : string }

let read path =
  let channel = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let write path data =
  let channel = open_out_bin path in
  Fun.protect ~finally:(fun () -> close_out_noerr channel) (fun () -> output_string channel data)

let environment pairs =
  let names = List.map fst pairs in
  let keep item = not (List.mem (List.hd (String.split_on_char '=' item)) names) in
  Array.of_list
    (List.filter keep (Array.to_list (Unix.environment ()))
    @ List.map (fun (key, value) -> key ^ "=" ^ value) pairs)

let with_temp callback =
  let path = Filename.temp_file "bb-process-" "" in
  Fun.protect
    ~finally:(fun () -> try Sys.remove path with Sys_error _ -> ())
    (fun () -> callback path)

let with_fd path flags callback =
  let fd = Unix.openfile path flags 0 in
  Fun.protect ~finally:(fun () -> Unix.close fd) (fun () -> callback fd)

let rec wait pid =
  try snd (Unix.waitpid [] pid) with Unix.Unix_error (Unix.EINTR, _, _) -> wait pid

let capture env input args src dst err =
  write src input;
  let pid =
    with_fd src [ Unix.O_RDONLY ] (fun stdin ->
        with_fd dst [ Unix.O_WRONLY; Unix.O_TRUNC ] (fun stdout ->
            with_fd err [ Unix.O_WRONLY; Unix.O_TRUNC ] (fun stderr ->
                Unix.create_process_env (List.hd args) (Array.of_list args) (environment env) stdin
                  stdout stderr)))
  in
  let status = wait pid in
  { status; stdout = read dst; stderr = read err }

let run ?(env = []) ?(input = "") args =
  if args = [] then Fault.invalid "Expected a command";
  try
    with_temp (fun src ->
        with_temp (fun dst -> with_temp (fun err -> capture env input args src dst err)))
  with
  | Unix.Unix_error (error, fn, _) ->
      Fault.io (List.hd args ^ ": " ^ fn ^ ": " ^ Unix.error_message error)
  | Sys_error message -> Fault.io (List.hd args ^ ": " ^ message)

let succeeded result = result.status = Unix.WEXITED 0

let diagnostic result =
  let status =
    match result.status with
    | Unix.WEXITED code -> "exit " ^ string_of_int code
    | Unix.WSIGNALED signal -> "signal " ^ string_of_int signal
    | Unix.WSTOPPED signal -> "stopped by signal " ^ string_of_int signal
  in
  let message = String.trim result.stderr in
  if message = "" then status else message ^ " (" ^ status ^ ")"

let output ?env ?input args =
  let result = run ?env ?input args in
  if succeeded result then result.stdout else Fault.io (List.hd args ^ ": " ^ diagnostic result)

let git_raw ?env ?input args = output ?env ?input ("git" :: args)
let git ?env ?input args = String.trim (git_raw ?env ?input args)

let uid () =
  let channel = open_in_bin "/dev/urandom" in
  Fun.protect
    ~finally:(fun () -> close_in_noerr channel)
    (fun () ->
      let bytes = really_input_string channel 16 in
      String.concat "" (List.init 16 (fun i -> Printf.sprintf "%02x" (Char.code bytes.[i]))))
