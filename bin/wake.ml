external posix_signal : int -> int = "bb_posix_signal"

open Botboard

type t = string

let hash s = Digest.to_hex (Digest.string s)

let private_dir dir =
  (try Unix.mkdir dir 0o700 with Unix.Unix_error (EEXIST, _, _) -> ());
  let s = Unix.lstat dir in
  if s.st_kind <> S_DIR || s.st_uid <> Unix.getuid () || s.st_perm land 0o077 <> 0 then
    Fault.io "Expected private local coordinator directory";
  dir

let local () =
  let git =
    Unix.realpath (Process.git [ "rev-parse"; "--path-format=absolute"; "--git-common-dir" ])
  in
  let stat = Unix.stat git in
  let key = hash (Printf.sprintf "%s:%d:%d" git stat.st_dev stat.st_ino) in
  let home = (Unix.getpwuid (Unix.getuid ())).pw_dir in
  let base = private_dir (Filename.concat home ".botboard-local") in
  Filename.concat base key

let read path = if Sys.file_exists path then Process.read path else ""

let write path data =
  let tmp, out = Filename.open_temp_file ~temp_dir:(Filename.dirname path) "wake" ".tmp" in
  Fun.protect
    ~finally:(fun () ->
      close_out_noerr out;
      if Sys.file_exists tmp then Sys.remove tmp)
    (fun () ->
      output_string out data;
      close_out out;
      Unix.rename tmp path)

let signal dir = if Sys.file_exists dir then write (private_dir dir ^ "/signal") (Process.uid ())
let generation dir = read (private_dir dir ^ "/signal")

let enabled dir =
  Sys.file_exists dir
  && Array.exists
       (fun name -> Filename.check_suffix name ".binding")
       (Sys.readdir (private_dir dir))

let prefix dir project = private_dir dir ^ "/" ^ hash project

let locked path f =
  let fd = Unix.openfile path [ O_CREAT; O_RDWR; O_CLOEXEC ] 0o600 in
  Fun.protect
    ~finally:(fun () -> Unix.close fd)
    (fun () ->
      Unix.lockf fd F_LOCK 0;
      f ())

let running base =
  let fd = Unix.openfile (base ^ ".running") [ O_CREAT; O_RDWR; O_CLOEXEC ] 0o600 in
  Fun.protect
    ~finally:(fun () -> Unix.close fd)
    (fun () ->
      try
        Unix.lockf fd F_TEST 0;
        false
      with Unix.Unix_error ((EACCES | EAGAIN), _, _) -> true)

let manage dir project action args =
  let base = prefix dir project in
  locked (base ^ ".gate") (fun () ->
      if action = "reset" && running base then Fault.conflict "Wait for the current turn to finish";
      Runner.manage ~base ~project action args)

let role dir project current = Runner.status ~base:(prefix dir project) current

let custom base =
  if Runner.managed (read (base ^ ".binding")) then
    Fault.conflict "Release the AI coordinator first"

let bind dir project args =
  let valid_exec program =
    (not (Filename.is_relative program))
    &&
      try
        (Unix.stat program).st_kind = S_REG
        &&
        (Unix.access program [ X_OK ];
         true)
      with Unix.Unix_error _ -> false
  in
  match args with
  | program :: _ when valid_exec program ->
      let base = prefix dir project in
      locked (base ^ ".gate") (fun () ->
          custom base;
          write (base ^ ".binding")
            (Yojson.Basic.to_string (`List (List.map (fun a -> `String a) args))))
  | _ -> Fault.invalid "Provide an absolute path to an executable"

let unbind dir project =
  let base = prefix dir project in
  locked (base ^ ".gate") (fun () ->
      custom base;
      if Sys.file_exists (base ^ ".binding") then Sys.remove (base ^ ".binding"))

let describe dir project =
  let base = prefix dir project in
  `Assoc
    [
      ("running", `Bool (running base));
      ("enabled", `Bool (Sys.file_exists (base ^ ".binding")));
      ( "last_exit",
        match int_of_string_opt (read (base ^ ".exit")) with None -> `Null | Some n -> `Int n );
    ]

let invoke base project binding =
  if Runner.managed binding then Runner.run ~base ~project binding
  else
    try
      let args =
        Yojson.Basic.(Util.(from_string binding |> to_list |> List.map to_string)) |> Array.of_list
      in
      Unix.putenv "BB_COORDINATOR_CHILD" "1";
      Unix.putenv "BB_PROJECT" project;
      Unix.putenv "BB_WAKE_FILE" (base ^ ".json");
      let pid = Unix.create_process args.(0) args Unix.stdin Unix.stdout Unix.stderr in
      match snd (Unix.waitpid [] pid) with
      | WEXITED n -> n
      | WSIGNALED n | WSTOPPED n -> 128 + posix_signal n
    with _ -> 127

(* Keep the run lock until the final queue check under the publisher's gate. *)
let supervise base project =
  let fd = Unix.openfile (base ^ ".running") [ O_CREAT; O_RDWR; O_CLOEXEC ] 0o600 in
  Unix.lockf fd F_TLOCK 0;
  let rec drain () =
    let pending =
      locked (base ^ ".gate") (fun () ->
          let token = read (base ^ ".pending") and binding = read (base ^ ".binding") in
          if binding = "" || token = read (base ^ ".sent") then (
            Unix.close fd;
            None)
          else Some (token, binding))
    in
    match pending with
    | None -> ()
    | Some (token, binding) ->
        let code = invoke base project binding in
        write (base ^ ".exit") (string_of_int code);
        write (base ^ ".sent") token;
        drain ()
  in
  drain ()

let detach f =
  flush_all ();
  match Unix.fork () with
  | 0 -> (
      try
        let null = Unix.openfile "/dev/null" [ O_RDWR ] 0 in
        List.iter (Unix.dup2 null) [ Unix.stdin; Unix.stdout; Unix.stderr ];
        Unix.close null;
        ignore (Unix.setsid ());
        if Unix.fork () = 0 then f ();
        Unix._exit 0
      with _ -> Unix._exit 1)
  | pid -> ignore (Unix.waitpid [] pid)

let deliver dir ~project ~force inbox =
  let base = prefix dir project in
  let payload = Yojson.Basic.to_string inbox in
  let changed =
    locked (base ^ ".gate") (fun () ->
        if
          (not (Sys.file_exists (base ^ ".binding")))
          || ((not force) && read (base ^ ".json") = payload)
        then false
        else (
          write (base ^ ".json") payload;
          write (base ^ ".pending") (Process.uid ());
          true))
  in
  if changed then
    let root = Process.git [ "rev-parse"; "--show-toplevel" ] in
    detach (fun () ->
        Unix.chdir root;
        supervise base project)
