(* RUN-1 to RUN-3 exercise bb in a private project, never the caller's board. *)
let exec tool args =
  let command = (tool, Array.of_list (tool :: args)) in
  let status = Lwt_main.run (Lwt_process.exec ~stdout:`Dev_null command) in
  if status <> Unix.WEXITED 0 then failwith (String.concat " " (tool :: args))

let write path text =
  Out_channel.with_open_text path (fun ch -> output_string ch text)

let bb = Option.value (Sys.getenv_opt "BB_BIN") ~default:"bb"

let fixture () =
  exec "git" [ "init"; "-q" ];
  exec bb [ "board"; "init"; "p001" ];
  exec bb [ "agent"; "register"; "p001"; "studio"; "Studio" ];
  exec bb
    [ "card"; "create"; "p001"; "exercise"; "Exercise"; "Test"; "project" ];
  List.iter
    (fun name -> Unix.mkdir name 0o700)
    [ "node_modules"; "voice"; "web" ];
  write "voice/test.mjs" "process.exit(1)";
  write "web/test.mjs" "process.exit(0)";
  exec "git" [ "add"; "web/test.mjs"; "voice/test.mjs" ];
  exec "git"
    [
      "-c";
      "user.name=Fixture";
      "-c";
      "user.email=test@localhost";
      "commit";
      "-qm";
      "snapshot";
    ];
  write "web/test.mjs" "process.exit(1)";
  Lwt_main.run (Lwt_process.pread ("git", [| "git"; "rev-parse"; "HEAD" |]))
  |> String.trim

let expect commit check expected =
  let status, detail = Lwt_main.run (Runner.run ~project:"p001" ~commit ~check) in
  if status <> expected then
    failwith (check ^ " returned " ^ status ^ " · " ^ detail);
  detail

let evidence () =
  let open Yojson.Safe.Util in
  Lwt_main.run (Runner.read "p001")
  |> member "state" |> member "evidence" |> to_list

let verify () =
  let commit = fixture () in
  assert (
    expect commit "canvas" "unrecorded"
    = "Studio needs an active exercise card.");
  exec bb [ "card"; "claim"; "p001"; "exercise"; "studio" ];
  assert (expect commit "web/test.mjs" "unrecorded" = "Unknown check.");
  assert (
    expect "HEAD" "canvas" "unrecorded"
    = "Source changed. Refresh before running.");
  ignore (expect commit "domain" "unrecorded");
  assert (evidence () = []);
  ignore (expect commit "canvas" "passed");
  ignore (expect commit "voice" "failed");
  let entries = evidence () in
  assert (List.length entries = 2);
  List.iter
    (fun entry ->
      assert (Yojson.Safe.Util.member "commit" entry = `String commit))
    entries;
  print_endline
    "Runner verified rejection, snapshot isolation and two recorded outcomes"

let () =
  List.iter
    (fun key ->
      if Option.is_some (Sys.getenv_opt key) then failwith ("Unset " ^ key))
    [ "GIT_DIR"; "GIT_WORK_TREE"; "GIT_COMMON_DIR"; "GIT_INDEX_FILE" ];
  let original = Sys.getcwd () in
  let root = Filename.temp_dir "runner-test-" "" in
  Fun.protect
    ~finally:(fun () ->
      Sys.chdir original;
      exec "/bin/rm" [ "-rf"; root ])
    (fun () ->
      Sys.chdir root;
      verify ())
