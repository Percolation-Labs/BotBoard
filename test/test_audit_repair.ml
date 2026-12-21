open Botboard

let rec remove path =
  match (Unix.lstat path).Unix.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun n -> remove (Filename.concat path n)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let accepted = function Response.Accepted value -> value | _ -> failwith "expected receipt"
let execute ?operation request = Client.execute ~operation request |> accepted
let run ?operation request = ignore (execute ?operation request)
let state () = (Client.snapshot ()).state

let current () =
  List.find (fun (card : Domain.card) -> card.project = "demo" && card.id = "work") (state ()).cards

let expect_conflict action =
  let before = (Client.snapshot ()).board_commit in
  (try
     action ();
     failwith "expected conflict"
   with Fault.E (Fault.Conflict _) -> ());
  assert ((Client.snapshot ()).board_commit = before)

let expect_invalid action =
  let before = (Client.snapshot ()).board_commit in
  (try
     action ();
     failwith "expected invalid argument"
   with Fault.E (Fault.Invalid _) -> ());
  assert ((Client.snapshot ()).board_commit = before)

let setup bundle =
  ignore (Client.execute ~operation:None (Request.Init None));
  ignore (Process.git [ "config"; "user.name"; "Audit repair fixture" ]);
  ignore (Process.git [ "config"; "user.email"; "fixture@localhost" ]);
  Process.write "source.txt" "source\n";
  ignore (Process.git [ "add"; "source.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Fixture source" ]);
  Process.write "map.json"
    {|{"modules":{"app":["source.txt"]},"finish_policy":"verified","max_active_cards":1}|};
  List.iter
    (fun project ->
      run (Request.Register { project; bundle_dir = bundle; map_file = "map.json" });
      run (Request.Agent { project; id = "worker"; name = "Worker"; model = None }))
    [ "demo"; "other" ];
  run
    (Request.Create
       {
         project = "demo";
         card = "work";
         title = "Work";
         acceptance = "Correct status";
         modules = [ "app" ];
       });
  Process.git [ "rev-parse"; "HEAD" ]

let claim operation =
  let actor : Action.actor = { project = "demo"; card = "work"; agent = "worker" } in
  let result = execute ~operation (Request.Claim actor) in
  { Action.actor; attempt = result.operation_id }

let record operation holder commit =
  let request = Request.Evidence { holder; commit; check = "fixture"; outcome = Domain.Passed } in
  let result = execute ~operation request in
  (request, result)

let finish holder commit = run (Request.Finish (holder, commit))

let reopen commit =
  run
    (Request.Reopen
       ({ project = "demo"; card = "work"; agent = "worker" }, commit, "recheck delivery"))

let correct ?(project = "demo") ?(outcome = Domain.Failed) receipt =
  execute
    (Request.Correct_evidence (project, "worker", receipt, outcome, "reported result was overstated"))

let reopened result = Yojson.Basic.Util.member "reopened" result.Response.result = `Bool true

let correction commit =
  let holder = claim "first-claim" in
  let original_request, original_result = record "first-evidence" holder commit in
  ignore (record "replacement-evidence" holder commit);
  finish holder commit;
  expect_conflict (fun () -> ignore (correct "first-evidence"));
  expect_invalid (fun () -> ignore (correct ~project:"other" "replacement-evidence"));
  expect_invalid (fun () -> ignore (correct ~outcome:Domain.Passed "replacement-evidence"));
  let before = (state ()).receipts in
  assert (reopened (correct "replacement-evidence"));
  assert ((current ()).status = Domain.Open);
  assert (List.for_all (fun receipt -> List.mem receipt (state ()).receipts) before);
  assert (execute ~operation:"first-evidence" original_request = original_result);
  expect_conflict (fun () -> ignore (correct "replacement-evidence"));
  let next = claim "second-claim" in
  expect_conflict (fun () -> finish next commit);
  ignore (record "second-evidence" next commit);
  finish next commit

let later_delivery commit =
  reopen commit;
  let next = claim "third-claim" in
  ignore (record "third-evidence" next commit);
  finish next commit;
  assert (not (reopened (correct "second-evidence")));
  assert ((current ()).status = Domain.Done);
  reopen commit;
  let next = claim "fourth-claim" in
  assert (not (reopened (correct ~outcome:Domain.Skipped "third-evidence")));
  assert ((current ()).status = Domain.Doing);
  assert (Option.get (current ()).holding |> fun h -> h.attempt = next.attempt);
  expect_conflict (fun () -> reopen commit);
  ignore (record "fourth-evidence" next commit);
  finish next commit

let cap commit =
  run
    (Request.Create
       {
         project = "demo";
         card = "other";
         title = "Other";
         acceptance = "Fill creation cap";
         modules = [ "app" ];
       });
  reopen commit;
  assert ((current ()).status = Domain.Open);
  expect_conflict (fun () ->
      run
        (Request.Create
           {
             project = "demo";
             card = "excess";
             title = "Excess";
             acceptance = "Creation still capped";
             modules = [ "app" ];
           }))

let () =
  let cwd = Sys.getcwd () in
  let manifest =
    if Filename.is_relative Sys.argv.(1) then Filename.concat cwd Sys.argv.(1) else Sys.argv.(1)
  in
  let directory = Filename.temp_file "bb-repair-" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove directory)
    (fun () ->
      Unix.chdir directory;
      let commit = setup (Filename.dirname manifest) in
      correction commit;
      later_delivery commit;
      cap commit)
