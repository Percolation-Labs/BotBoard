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
  write "edge_ok.sh" "#!/bin/sh\necho edge-boundary-ok\nexit 0\n";
  Unix.chmod "edge_ok.sh" 0o755;
  write "edge_fail.sh" "#!/bin/sh\necho edge-contract-broken >&2\nexit 2\n";
  Unix.chmod "edge_fail.sh" 0o755;
  write "edge_stream.sh"
    "#!/bin/sh\necho stream-step-1\nsleep 0.25\necho stream-step-2\nexit 0\n";
  Unix.chmod "edge_stream.sh" 0o755;
  exec "git"
    [
      "add";
      "web/test.mjs";
      "voice/test.mjs";
      "edge_ok.sh";
      "edge_fail.sh";
      "edge_stream.sh";
    ];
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
  write "edge_ok.sh" "#!/bin/sh\nexit 99\n";
  Lwt_main.run (Lwt_process.pread ("git", [| "git"; "rev-parse"; "HEAD" |]))
  |> String.trim

let expect ?command commit check expected =
  let status, detail =
    match command with
    | Some command ->
        let outcome =
          Lwt_main.run
            (Runner.run_command ~command ~project:"p001" ~commit ~check ())
        in
        assert (outcome.duration_ms >= 0);
        (outcome.status, outcome.detail)
    | None -> Lwt_main.run (Runner.run ~project:"p001" ~commit ~check)
  in
  if status <> expected then
    failwith (check ^ " returned " ^ status ^ " · " ^ detail);
  detail

let contains ~sub text =
  let n = String.length sub and m = String.length text in
  let rec loop i =
    i + n <= m && (String.sub text i n = sub || loop (i + 1))
  in
  loop 0

let evidence_for project =
  let open Yojson.Safe.Util in
  Lwt_main.run (Runner.read project)
  |> member "state" |> member "evidence" |> to_list

let evidence () = evidence_for "p001"

let verify () =
  let commit = fixture () in
  let edge_ok : Runner.command =
    { argv = [ "./edge_ok.sh" ]; cwd = ""; timeout_seconds = 30; mode = Archive }
  in
  let edge_fail : Runner.command =
    { argv = [ "./edge_fail.sh" ]; cwd = ""; timeout_seconds = 30; mode = Archive }
  in
  let edge_stream : Runner.command =
    {
      argv = [ "./edge_stream.sh" ];
      cwd = "";
      timeout_seconds = 30;
      mode = Archive;
    }
  in
  let edge_worktree : Runner.command =
    { argv = [ "./edge_ok.sh" ]; cwd = ""; timeout_seconds = 30; mode = Worktree }
  in
  (* Project-declared edge check runs locally even without an exercise card,
     using the committed archive and ignoring dirty worktree edits. *)
  let local_ok = expect ~command:edge_ok commit "edge-ok" "passed" in
  assert (contains ~sub:"local run" local_ok);
  assert (contains ~sub:"edge-boundary-ok" local_ok);
  let local_fail = expect ~command:edge_fail commit "edge-fail" "failed" in
  assert (contains ~sub:"edge-contract-broken" local_fail);
  let dirty_wt = expect ~command:edge_worktree commit "edge-wt" "unrecorded" in
  assert (contains ~sub:"uncommitted changes" dirty_wt);

  (* Live streaming delivers incremental bounded output and wall-clock duration_ms. *)
  let chunks = ref [] in
  let stream_outcome =
    Lwt_main.run
      (Runner.run_command
         ~on_output:(fun text -> chunks := text :: !chunks)
         ~command:edge_stream ~project:"p001" ~commit ~check:"edge-stream" ())
  in
  assert (stream_outcome.status = "passed");
  assert (stream_outcome.duration_ms >= 100);
  let streamed = List.rev !chunks in
  assert (streamed <> []);
  assert (List.exists (contains ~sub:"stream-step-1") streamed);
  assert (List.exists (contains ~sub:"stream-step-2") streamed);
  assert (contains ~sub:"stream-step-2" stream_outcome.detail);

  (* Exceptions raised inside on_output never break check execution. *)
  let callback_err_outcome =
    Lwt_main.run
      (Runner.run_command
         ~on_output:(fun _ -> failwith "ignored callback error")
         ~command:edge_ok ~project:"p001" ~commit ~check:"edge-ok" ())
  in
  assert (callback_err_outcome.status = "passed");
  assert (callback_err_outcome.duration_ms >= 0);
  assert (evidence () = []);

  (* Legacy built-in checks still require an active studio/exercise card. *)
  assert (
    expect commit "canvas" "unrecorded"
    = "Studio needs an active exercise card.");
  exec bb [ "card"; "claim"; "p001"; "exercise"; "studio" ];
  assert (
    String.starts_with ~prefix:"Unknown check."
      (expect commit "web/test.mjs" "unrecorded"));
  assert (
    expect "HEAD" "canvas" "unrecorded"
    = "Source changed. Refresh before running.");
  ignore (expect commit "domain" "unrecorded");
  assert (evidence () = []);
  ignore (expect commit "canvas" "passed");
  ignore (expect commit "voice" "failed");
  (* With an active exercise card, project-declared edge checks also record on board. *)
  let rec_ok = expect ~command:edge_ok commit "edge-ok" "passed" in
  assert (contains ~sub:"recorded" rec_ok);
  let rec_fail = expect ~command:edge_fail commit "edge-fail" "failed" in
  assert (contains ~sub:"recorded" rec_fail);
  assert (contains ~sub:"edge-contract-broken" rec_fail);
  let entries = evidence () in
  assert (List.length entries = 4);
  List.iter
    (fun entry ->
      assert (Yojson.Safe.Util.member "commit" entry = `String commit))
    entries

let verify_enable_recording () =
  exec "git" [ "init"; "-q" ];
  exec bb [ "board"; "init"; "p002" ];
  write "edge_ok.sh" "#!/bin/sh\necho recording-boundary-ok\nexit 0\n";
  Unix.chmod "edge_ok.sh" 0o755;
  exec "git" [ "add"; "edge_ok.sh" ];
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
  let commit =
    Lwt_main.run (Lwt_process.pread ("git", [| "git"; "rev-parse"; "HEAD" |]))
    |> String.trim
  in
  let cmd : Runner.command =
    { argv = [ "./edge_ok.sh" ]; cwd = ""; timeout_seconds = 30; mode = Archive }
  in
  let before =
    Lwt_main.run
      (Runner.run_command ~command:cmd ~project:"p002" ~commit ~check:"edge-ok" ())
  in
  assert (before.status = "passed");
  assert (before.duration_ms >= 0);
  assert (contains ~sub:"not recorded on board" before.detail);
  assert (evidence_for "p002" = []);

  (* enable_recording registers studio and creates+claims exercise idempotently. *)
  assert (Lwt_main.run (Runner.enable_recording ~project:"p002") = Ok ());
  assert (Lwt_main.run (Runner.enable_recording ~project:"p002") = Ok ());

  (* Subsequent run_command records durable evidence on the board. *)
  let after =
    Lwt_main.run
      (Runner.run_command ~command:cmd ~project:"p002" ~commit ~check:"edge-ok" ())
  in
  assert (after.status = "passed");
  assert (after.duration_ms >= 0);
  assert (contains ~sub:"recorded" after.detail);
  assert (not (contains ~sub:"not recorded" after.detail));
  assert (not (contains ~sub:"unrecorded" after.detail));
  let entries = evidence_for "p002" in
  assert (List.length entries = 1);
  assert (Yojson.Safe.Util.member "commit" (List.hd entries) = `String commit);
  assert (Yojson.Safe.Util.member "check" (List.hd entries) = `String "edge-ok");
  assert (Yojson.Safe.Util.member "outcome" (List.hd entries) = `String "passed")

let verify_enable_recording_conflict () =
  exec "git" [ "init"; "-q" ];
  exec bb [ "board"; "init"; "p003" ];
  exec bb [ "agent"; "register"; "p003"; "other"; "Other" ];
  exec bb
    [ "card"; "create"; "p003"; "exercise"; "Exercise"; "Test"; "project" ];
  exec bb [ "card"; "claim"; "p003"; "exercise"; "other" ];
  match Lwt_main.run (Runner.enable_recording ~project:"p003") with
  | Error msg -> assert (contains ~sub:"another agent" msg)
  | Ok () -> failwith "Expected conflict when exercise is held by another agent"

let with_temp_dir prefix f =
  let original = Sys.getcwd () in
  let root = Filename.temp_dir prefix "" in
  Fun.protect
    ~finally:(fun () ->
      Sys.chdir original;
      exec "/bin/rm" [ "-rf"; root ])
    (fun () ->
      Sys.chdir root;
      f ())

let () =
  List.iter
    (fun key ->
      if Option.is_some (Sys.getenv_opt key) then failwith ("Unset " ^ key))
    [ "GIT_DIR"; "GIT_WORK_TREE"; "GIT_COMMON_DIR"; "GIT_INDEX_FILE" ];
  with_temp_dir "runner-test-" verify;
  with_temp_dir "runner-test-rec-" verify_enable_recording;
  with_temp_dir "runner-test-conflict-" verify_enable_recording_conflict;
  print_endline
    "Runner verified rejection, snapshot isolation, live streaming, timing, \
     enable_recording and recorded outcomes"
