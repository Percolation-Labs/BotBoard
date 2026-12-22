open Botboard

let rec remove path =
  match (Unix.lstat path).Unix.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun name -> remove (Filename.concat path name)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let accepted = function
  | Response.Accepted result -> result
  | _ -> failwith "Expected a mutation receipt"

let contains text part =
  let rec scan at =
    at + String.length part <= String.length text
    && (String.sub text at (String.length part) = part || scan (at + 1))
  in
  scan 0

let assert_event_kind expected =
  let event = Process.git [ "show"; "refs/heads/botboard:event.json" ] in
  assert (contains event ("\"event_kind\":\"" ^ expected ^ "\""))

let execute ?operation request = Client.execute ~operation request

let local_check (holder : Action.holder) argv =
  Check_run.run ~operation:None
    ([ "check"; "run"; "demo"; "one"; "ada"; holder.attempt; "local"; "--" ] @ argv)

let check_failed holder argv =
  (try
     ignore (local_check holder argv);
     failwith "Expected a failed command check"
   with Fault.E (Fault.Conflict _) -> ());
  let report = List.hd (Client.snapshot ()).state.evidence in
  assert (report.check = "local" && report.outcome = Domain.Failed)

let check_preflight holder =
  Process.write ".git/info/exclude" "map.json\n";
  let before = (Client.snapshot ()).board_commit in
  (try
     ignore (local_check { holder with attempt = "stale" } [ "sh"; "-c"; "touch forbidden" ]);
     failwith "Expected stale attempt refusal"
   with Fault.E (Fault.Conflict _) -> ());
  (try
     ignore
       (Check_run.run ~operation:(Some "retry")
          [ "check"; "run"; "demo"; "one"; "ada"; holder.attempt; "local"; "--"; "true" ]);
     failwith "Expected operation ID refusal"
   with Fault.E (Fault.Invalid _) -> ());
  assert (not (Sys.file_exists "forbidden"));
  assert ((Client.snapshot ()).board_commit = before)

let command_checks holder =
  check_preflight holder;
  ignore (local_check holder [ "sh"; "-c"; "test -f hello.txt" ]);
  assert ((List.hd (Client.snapshot ()).state.evidence).outcome = Domain.Passed);
  check_failed holder [ "sh"; "-c"; "exit 7" ];
  check_failed holder [ Filename.concat (Sys.getcwd ()) "missing-command" ];
  let before = (Client.snapshot ()).board_commit in
  Process.write "draft.txt" "untracked\n";
  (try
     ignore (local_check holder [ "sh"; "-c"; "exit 0" ]);
     failwith "Expected dirty source refusal"
   with Fault.E (Fault.Conflict _) -> ());
  assert ((Client.snapshot ()).board_commit = before);
  Sys.remove "draft.txt";
  check_failed holder [ "sh"; "-c"; "printf changed > hello.txt" ];
  Process.write "hello.txt" "hello\n";
  check_failed holder [ "git"; "commit"; "--allow-empty"; "-qm"; "Moved during check" ];
  ignore (local_check holder [ "sh"; "-c"; "exit 0" ]);
  (* The explicit command above may refresh the index; the runner itself must not. *)
  let index = Process.read ".git/index" in
  Process.write "hello.txt" "hello\n";
  ignore (local_check holder [ "sh"; "-c"; "exit 0" ]);
  assert (Process.read ".git/index" = index)

let refused request expected =
  let before = (Client.snapshot ()).board_commit in
  let index = Process.read ".git/index" in
  (try
     ignore (execute request);
     failwith "Expected a completion refusal"
   with Fault.E (Fault.Conflict message) ->
     assert (String.starts_with ~prefix:"Commit first:" message);
     assert (List.mem expected (String.split_on_char '"' message)));
  assert ((Client.snapshot ()).board_commit = before);
  assert (Process.read ".git/index" = index)

let dirty_completion holder commit =
  let finish = Request.Finish (holder, commit) in
  Process.write "hello.txt" "unstaged\n";
  refused finish "hello.txt";
  ignore (Process.git [ "add"; "hello.txt" ]);
  Process.write "hello.txt" "hello\n";
  refused finish "hello.txt";
  (* Worktree matches, index does not. *)
  ignore (Process.git [ "add"; "hello.txt" ]);
  ignore (Process.git [ "mv"; "hello.txt"; "renamed.txt" ]);
  refused finish "hello.txt";
  (* Both sides of a rename matter. *)
  ignore (Process.git [ "mv"; "renamed.txt"; "hello.txt" ]);
  Process.write "hello.txt" "committed change\n";
  ignore (Process.git [ "add"; "hello.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Changed card file" ]);
  refused finish "hello.txt";
  (* A clean tree cannot finish against stale card content. *)
  Process.write "hello.txt" "hello\n";
  ignore (Process.git [ "add"; "hello.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Restore card content" ])

let hold_other_file () =
  ignore
    (execute
       (Request.Create
          {
            project = "demo";
            card = "other";
            title = "Independent work";
            acceptance = "Separate file";
            modules = [ "app" ];
          }));
  let actor : Action.actor = { project = "demo"; card = "other"; agent = "ada" } in
  let claim = execute (Request.Claim actor) |> accepted in
  let other : Action.holder = { actor; attempt = claim.operation_id } in
  ignore (execute (Request.Acquire { holder = other; kind = Domain.File; name = "other.txt" }))

let shared_completion bundle holder commit =
  Process.write "map.json" {|{"modules":{"app":["hello.txt","draft[1].txt","other.txt"]}}|};
  ignore
    (execute (Request.Configure { project = "demo"; bundle_dir = bundle; map_file = "map.json" }));
  Process.write ".gitignore" "draft*\n";
  Process.write "draft[1].txt" "mapped ignored draft\n";
  refused (Request.Finish (holder, commit)) "draft[1].txt";
  Sys.remove "draft[1].txt";
  hold_other_file ();
  Process.write "other.txt" "another card's draft\n";
  Process.write "unrelated.txt" "unmapped independent work\n";
  ignore (Process.git [ "add"; "unrelated.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Unrelated source commit" ]);
  Process.write "hello.txt" "hello\n";
  let index = Process.read ".git/index" in
  Unix.mkdir "nested" 0o700;
  Unix.chdir "nested";
  let result =
    try execute ~operation:"typed-finish" (Request.Finish (holder, commit))
    with Fault.E error -> failwith (snd (Fault.explain error))
  in
  Unix.chdir "..";
  assert (Process.read ".git/index" = index);
  Process.write "hello.txt" "later work\n";
  assert (execute ~operation:"typed-finish" (Request.Finish (holder, commit)) = result)

let setup bundle =
  ignore (execute (Request.Init None));
  ignore (Process.git [ "config"; "user.name"; "Typed client test" ]);
  ignore (Process.git [ "config"; "user.email"; "test@localhost" ]);
  Process.write "hello.txt" "hello\n";
  ignore (Process.git [ "add"; "hello.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Source" ]);
  Process.write "map.json" {|{"modules":{"app":["hello.txt"]}}|};
  ignore
    (execute (Request.Register { project = "demo"; bundle_dir = bundle; map_file = "map.json" }));
  assert_event_kind "project.registered";
  ignore (execute (Request.Agent { project = "demo"; id = "ada"; name = "Ada"; model = None }));
  assert_event_kind "agent.registered";
  ignore
    (execute
       (Request.Create
          {
            project = "demo";
            card = "one";
            title = "Typed flow";
            acceptance = "Exact evidence";
            modules = [ "app" ];
          }));
  assert_event_kind "card.created";
  ()

let exercise bundle =
  setup bundle;
  let actor : Action.actor = { project = "demo"; card = "one"; agent = "ada" } in
  let claim = execute ~operation:"typed-claim" (Request.Claim actor) in
  assert_event_kind "card.claimed";
  let holder : Action.holder = { actor; attempt = (accepted claim).operation_id } in
  command_checks holder;
  ignore (execute (Request.Acquire { holder; kind = Domain.File; name = "hello.txt" }));
  assert_event_kind "resource.acquired";
  ignore (execute (Request.Acquire_files (holder, Request.Module "app")));
  let commit = Process.git [ "rev-parse"; "HEAD" ] in
  ignore (execute (Request.Evidence { holder; commit; check = "unit"; outcome = Domain.Passed }));
  assert_event_kind "check.recorded";
  dirty_completion holder commit;
  shared_completion bundle holder commit;
  Process.write "notes.txt" "new module\n";
  ignore (Process.git [ "add"; "notes.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Add a mapped notes file" ]);
  Process.write "map.json"
    {|{"modules":{"app":["hello.txt","draft[1].txt","other.txt","unrelated.txt"],"notes":["notes.txt"]}}|};
  ignore (execute (Request.Configure_map { project = "demo"; map_file = "map.json" }));
  assert_event_kind "project.configured";
  let snapshot = Client.snapshot () in
  assert (
    (List.find (fun (c : Domain.card) -> c.id = "one") snapshot.state.cards).status = Domain.Done);
  assert (List.for_all (fun (r : Domain.resource) -> r.card <> "one") snapshot.state.resources);
  (* An old CLI retry returns its original receipt, not a new transition. *)
  let replay = Client.run ~operation:(Some "typed-claim") [ "claim"; "demo"; "one"; "ada" ] in
  assert (replay = Response.json claim);
  assert ((Client.snapshot ()).board_commit = snapshot.board_commit);
  (try
     ignore
       (execute
          (Request.Register
             { project = "missing"; bundle_dir = "missing-bundle"; map_file = "map.json" }));
     failwith "Expected a typed filesystem failure"
   with Fault.E (Fault.Io _) -> ());
  assert ((Client.snapshot ()).board_commit = snapshot.board_commit)

let processes () =
  let result = Process.run [ "sh"; "-c"; "printf out; printf err >&2; exit 7" ] in
  assert (result.status = Unix.WEXITED 7 && result.stdout = "out" && result.stderr = "err");
  assert (not (Process.succeeded result));
  try
    ignore (Process.run [ Filename.concat (Sys.getcwd ()) "missing-executable" ]);
    failwith "Expected a typed launch failure"
  with Fault.E (Fault.Io _) -> ()

let () =
  let cwd = Sys.getcwd () in
  let manifest =
    if Filename.is_relative Sys.argv.(1) then Filename.concat cwd Sys.argv.(1) else Sys.argv.(1)
  in
  let bundle = Filename.dirname manifest in
  let directory = Filename.temp_file "bb-typed-" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove directory)
    (fun () ->
      Unix.chdir directory;
      exercise bundle;
      processes ())
