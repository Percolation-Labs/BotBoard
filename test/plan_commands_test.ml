open Botboard

let execute request = Client.execute ~operation:None request
let snapshot () = (Client.snapshot ()).board_commit

let accepted = function
  | Response.Accepted receipt -> receipt
  | _ -> failwith "Expected accepted operation"

let rec remove path =
  match (Unix.lstat path).Unix.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun name -> remove (Filename.concat path name)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let refused f =
  let before = snapshot () in
  (try
     ignore (f ());
     failwith "Expected planning refusal"
   with Fault.E (Fault.Invalid _ | Fault.Conflict _) -> ());
  assert (snapshot () = before)

let command ?operation args =
  match Plan_commands.run ~operation ("plan" :: args) with
  | Some result -> result
  | None -> failwith "Expected structured planning command"

let phase ?operation (holder : Action.holder) phase commit details =
  command ?operation
    ([ phase; "demo"; holder.actor.card; holder.actor.agent; holder.attempt; commit ] @ details)

let raw (holder : Action.holder) phase commit details =
  let text =
    String.concat " " [ "plan.v1"; phase; holder.actor.card; holder.attempt; commit; details ]
  in
  execute (Request.Message { project = "demo"; actor = holder.actor.agent; target = "all"; text })

let participant id =
  ignore (execute (Request.Agent { project = "demo"; id; name = id; model = None }));
  ignore
    (execute
       (Request.Create
          { project = "demo"; card = id; title = id; acceptance = "Reviewed"; modules = [ "app" ] }));
  let actor : Action.actor = { project = "demo"; card = id; agent = id } in
  let receipt = execute (Request.Claim actor) |> accepted in
  { Action.actor; attempt = receipt.operation_id }

let setup bundle =
  ignore (execute (Request.Init None));
  ignore (Process.git [ "config"; "user.name"; "Planning test" ]);
  ignore (Process.git [ "config"; "user.email"; "planning@localhost" ]);
  Process.write "source.txt" "Source\n";
  ignore (Process.git [ "add"; "source.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Source" ]);
  Process.write "map.json" {|{"modules":{"app":["source.txt"]}}|};
  ignore
    (execute (Request.Register { project = "demo"; bundle_dir = bundle; map_file = "map.json" }));
  let owner = participant "owner" in
  let reviewer = participant "reviewer" in
  (owner, reviewer, Process.git [ "rev-parse"; "HEAD" ])

let malformed owner commit =
  assert (Plan_commands.run ~operation:None [ "card"; "list"; "demo" ] = None);
  refused (fun () -> command [ "design" ]);
  refused (fun () -> phase owner "schematic" commit [ "  " ]);
  refused (fun () -> phase owner "design" commit []);
  refused (fun () -> phase owner "design" commit [ "reviewer injected" ]);
  refused (fun () ->
      execute
        (Request.Message
           { project = "demo"; actor = "owner"; target = "all"; text = "plan.v1 malformed" }))

let design_checks owner reviewer commit =
  ignore (phase owner "schematic" "HEAD" [ "Map the source" ]);
  let messages = (Client.snapshot ()).state.messages in
  assert (
    List.exists
      (fun (m : Domain.message) ->
        m.text
        = String.concat " "
            [ "plan.v1"; "schematic"; owner.actor.card; owner.attempt; commit; "Map the source" ])
      messages);
  refused (fun () -> phase owner "schematic" commit [ "Cannot replace unfinished cycle" ]);
  refused (fun () -> phase owner "design" commit [ "reviewer"; "reviewer" ]);
  refused (fun () -> raw owner "design" commit "reviewer reviewer");
  refused (fun () -> phase owner "design" commit [ "unknown" ]);
  refused (fun () -> raw owner "design" commit "unknown");
  refused (fun () -> phase reviewer "design" commit [ "owner" ]);
  ignore (phase owner "design" commit [ "reviewer" ]);
  refused (fun () -> phase owner "open" commit [ "Missing agreement" ]);
  refused (fun () -> raw owner "open" commit "Missing agreement")

let agreement_checks owner reviewer commit =
  ignore (Process.git [ "commit"; "--allow-empty"; "-qm"; "Later source" ]);
  let later = Process.git [ "rev-parse"; "HEAD" ] in
  refused (fun () -> phase reviewer "agree" later [ "Wrong revision" ]);
  refused (fun () -> raw reviewer "agree" later "Wrong revision");
  ignore (execute (Request.Wait (reviewer, "Temporarily unavailable")));
  refused (fun () -> phase reviewer "agree" commit [ "Inactive attempt" ]);
  refused (fun () -> raw reviewer "agree" commit "Inactive attempt");
  ignore (execute (Request.Resume reviewer));
  let receipt = phase ~operation:"review-agreement" reviewer "agree" commit [ "Reviewed" ] in
  ignore (execute (Request.Wait (reviewer, "Temporarily unavailable")));
  refused (fun () -> phase owner "open" commit [ "Reviewer inactive" ]);
  ignore (execute (Request.Resume reviewer));
  ignore (phase owner "open" commit [ "All reviewers agreed" ]);
  ignore (phase owner "iteration" later [ "Implementation follows agreement" ]);
  let before = snapshot () in
  assert (phase ~operation:"review-agreement" reviewer "agree" commit [ "Reviewed" ] = receipt);
  assert (snapshot () = before)

let retractions owner reviewer =
  ignore (phase owner "schematic" "HEAD" [ "Follow-up cycle" ]);
  let proposal = phase reviewer "proposal" "HEAD" [ "Candidate for review" ] in
  let operation = Yojson.Basic.Util.(proposal |> member "operation_id" |> to_string) in
  refused (fun () -> command [ "retract"; "demo"; "owner"; operation; "Wrong sender" ]);
  ignore (command [ "retract"; "demo"; "reviewer"; operation; "Withdraw candidate explicitly" ]);
  ignore (phase owner "design" "HEAD" [ "reviewer" ]);
  ignore (phase reviewer "object" "HEAD" [ "Clarify the candidate" ]);
  refused (fun () -> phase reviewer "agree" "HEAD" [ "No revised design yet" ]);
  refused (fun () -> phase owner "open" "HEAD" [ "Unresolved objection" ]);
  ignore (phase owner "design" "HEAD" [ "reviewer" ]);
  ignore (phase reviewer "agree" "HEAD" [ "Reviewed follow-up" ]);
  ignore (phase owner "open" "HEAD" [ "Follow-up agreed" ]);
  ignore (Plan_audit.audit ~project:"demo" ~roster:[ "reviewer" ])

let exercise bundle =
  let owner, reviewer, commit = setup bundle in
  malformed owner commit;
  design_checks owner reviewer commit;
  agreement_checks owner reviewer commit;
  retractions owner reviewer

let () =
  let cwd = Sys.getcwd () in
  let manifest =
    if Filename.is_relative Sys.argv.(1) then Filename.concat cwd Sys.argv.(1) else Sys.argv.(1)
  in
  let directory = Filename.temp_file "bb-plan-" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove directory)
    (fun () ->
      Unix.chdir directory;
      exercise (Filename.dirname manifest))
