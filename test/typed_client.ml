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
  ignore (execute (Request.Finish (holder, commit)));
  let snapshot = Client.snapshot () in
  assert ((List.hd snapshot.state.cards).status = Domain.Done);
  assert (snapshot.state.resources = []);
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
