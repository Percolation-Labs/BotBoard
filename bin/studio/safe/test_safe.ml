let fail msg =
  prerr_endline ("FAIL: " ^ msg);
  exit 1

let assert_true msg cond = if not cond then fail msg

let run_git cwd args =
  match Lwt_main.run (Studio_safe.Git.run ~cwd args) with
  | Ok out -> String.trim out
  | Error e -> fail ("git failed: " ^ String.concat " " args ^ ": " ^ e)

let test_fs () =
  let base = Filename.temp_file "bb-safe-fs-" "" in
  Sys.remove base;
  Unix.mkdir base 0o700;
  Fun.protect
    ~finally:(fun () -> Studio_safe.Fs.remove_tree base)
    (fun () ->
      let regular = Filename.concat base "ok.txt" in
      Out_channel.with_open_bin regular (fun oc -> output_string oc "hello world");
      assert_true "reads regular file"
        (Studio_safe.Fs.read_regular_capped regular = Some "hello world");
      assert_true "rejects file exceeding limit"
        (Studio_safe.Fs.read_regular_capped ~limit:5 regular = None);
      let link = Filename.concat base "link.txt" in
      Unix.symlink regular link;
      assert_true "rejects symlink" (Studio_safe.Fs.read_regular_capped link = None);
      let priv = Filename.concat base "priv" in
      assert_true "creates private dir" (Studio_safe.Fs.ensure_private_dir priv = Ok ());
      let wide = Filename.concat base "wide" in
      Unix.mkdir wide 0o755;
      Unix.chmod wide 0o755;
      assert_true "rejects group/world-accessible dir"
        (match Studio_safe.Fs.ensure_private_dir wide with Error _ -> true | Ok () -> false))

let test_git_and_batch () =
  let base = Filename.temp_file "bb-safe-git-" "" in
  Sys.remove base;
  Unix.mkdir base 0o700;
  Fun.protect
    ~finally:(fun () -> Studio_safe.Fs.remove_tree base)
    (fun () ->
      ignore (run_git base [ "init"; "-q" ]);
      let sub = Filename.concat base "dir" in
      Unix.mkdir sub 0o700;
      Out_channel.with_open_bin (Filename.concat sub "a.txt") (fun oc -> output_string oc "alpha");
      ignore (run_git base [ "add"; "." ]);
      ignore
        (run_git base
           [ "-c"; "user.name=T"; "-c"; "user.email=t@t"; "commit"; "-qm"; "seed" ]);
      let victim = Filename.concat base "victim.txt" in
      Out_channel.with_open_bin victim (fun oc -> output_string oc "INTACT");
      (match Lwt_main.run (Studio_safe.Git.resolve_commit ~cwd:base ("--output=" ^ victim)) with
      | Error _ -> ()
      | Ok _ -> fail "resolve_commit accepted --output option");
      assert_true "victim untouched" (Studio_safe.Fs.read_regular_capped victim = Some "INTACT");
      let head =
        match Lwt_main.run (Studio_safe.Git.resolve_commit ~cwd:base "HEAD") with
        | Ok oid -> oid
        | Error e -> fail ("resolve HEAD failed: " ^ e)
      in
      let entries =
        match
          Lwt_main.run
            (Studio_safe.Git.cat_file_batch ~cwd:base
               [ head ^ ":dir"; head ^ ":missing.txt"; head ^ ":dir/a.txt"; head ])
        with
        | Ok xs -> xs
        | Error e -> fail ("cat_file_batch failed: " ^ e)
      in
      assert_true "batch handles tree + missing + blob + commit without desync"
        (entries
        = [
            Studio_safe.Git.Other;
            Studio_safe.Git.Missing;
            Studio_safe.Git.Blob "alpha";
            Studio_safe.Git.Other;
          ]))

let test_board_events () =
  assert_true "ci request project"
    (Studio_safe.Board_events.request_project [ "ci"; "break"; "demo"; "main_broken" ] = "demo");
  assert_true "promise_breach recognized"
    (Studio_safe.Board_events.ci_break_kind
       [ "say"; "demo"; "a"; "all"; "ci.break.v1 promise_breach c1 sha detail" ]
    = Some "promise_breach");
  let bad_utf8 = String.make 10 '\x80' in
  assert_true "utf8_prefix never underflows on continuation bytes"
    (Studio_safe.Board_events.utf8_prefix 5 bad_utf8 = "")

let () =
  test_fs ();
  test_git_and_batch ();
  test_board_events ();
  print_endline "studio_safe tests passed"
