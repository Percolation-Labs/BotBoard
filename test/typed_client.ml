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

let execute ?operation request = Client.execute ~operation request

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
  ignore (execute (Request.Agent { project = "demo"; id = "ada"; name = "Ada"; model = None }));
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
  ()

let exercise bundle =
  setup bundle;
  let actor : Action.actor = { project = "demo"; card = "one"; agent = "ada" } in
  let claim = execute ~operation:"typed-claim" (Request.Claim actor) in
  let holder : Action.holder = { actor; attempt = (accepted claim).operation_id } in
  ignore (execute (Request.Acquire { holder; kind = Domain.File; name = "hello.txt" }));
  ignore (execute (Request.Acquire_files (holder, Request.Module "app")));
  let commit = Process.git [ "rev-parse"; "HEAD" ] in
  ignore (execute (Request.Evidence { holder; commit; check = "unit"; outcome = Domain.Passed }));
  dirty_completion holder commit;
  shared_completion bundle holder commit;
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
