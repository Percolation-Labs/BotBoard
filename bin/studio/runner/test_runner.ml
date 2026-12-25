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
  exec "git" [ "add"; "web/test.mjs"; "voice/test.mjs"; "edge_ok.sh"; "edge_fail.sh" ];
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
    Lwt_main.run
      (match command with
      | Some command ->
          Runner.run_command ~command ~project:"p001" ~commit ~check
      | None -> Runner.run ~project:"p001" ~commit ~check)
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

let evidence () =
  let open Yojson.Safe.Util in
  Lwt_main.run (Runner.read "p001")
  |> member "state" |> member "evidence" |> to_list

let verify () =
  let commit = fixture () in
  let edge_ok : Runner.command =
    { argv = [ "./edge_ok.sh" ]; cwd = ""; timeout_seconds = 30; mode = Archive }
  in
  let edge_fail : Runner.command =
    { argv = [ "./edge_fail.sh" ]; cwd = ""; timeout_seconds = 30; mode = Archive }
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
    entries;
  print_endline
    "Runner verified rejection, snapshot isolation, project edge checks and recorded outcomes"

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
