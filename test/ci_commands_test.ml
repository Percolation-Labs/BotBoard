open Botboard

let execute request = Client.execute ~operation:None request
let snapshot () = (Client.snapshot ()).board_commit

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
     failwith "Expected CI break refusal"
   with Fault.E (Fault.Invalid _ | Fault.Conflict _) -> ());
  assert (snapshot () = before)

let command ?operation args =
  match Ci_commands.run ~operation ("ci" :: args) with
  | Some result -> result
  | None -> failwith "Expected CI command"

let setup bundle =
  ignore (execute (Request.Init None));
  ignore (Process.git [ "config"; "user.name"; "CI test" ]);
  ignore (Process.git [ "config"; "user.email"; "ci@localhost" ]);
  Process.write "source.txt" "Source\n";
  ignore (Process.git [ "add"; "source.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Source" ]);
  Process.write "map.json" {|{"modules":{"app":["source.txt"]}}|};
  ignore
    (execute (Request.Register { project = "demo"; bundle_dir = bundle; map_file = "map.json" }));
  ignore (execute (Request.Agent { project = "demo"; id = "ada"; name = "Ada"; model = None }));
  ignore (execute (Request.Agent { project = "demo"; id = "bob"; name = "Bob"; model = None }));
  ignore
    (execute
       (Request.Create
          {
            project = "demo";
            card = "ci-work";
            title = "Rebase work";
            acceptance = "Linear main";
            modules = [ "app" ];
          }));
  Process.git [ "rev-parse"; "HEAD" ]

let exercise bundle =
  let commit = setup bundle in
  assert (Ci_commands.run ~operation:None [ "card"; "list"; "demo" ] = None);
  refused (fun () -> command [ "break" ]);
  refused (fun () -> command [ "break"; "demo"; "bogus_kind"; "ci-work"; "ada"; "HEAD"; "detail" ]);
  refused (fun () -> command [ "break"; "demo"; "main_broken"; "missing"; "ada"; "HEAD"; "detail" ]);
  refused (fun () -> command [ "break"; "demo"; "main_broken"; "ci-work"; "ada"; "HEAD"; "   " ]);
  refused (fun () ->
      command [ "break"; "demo"; "main_broken"; "ci-work"; "ada"; String.make 40 'f'; "bad oid" ]);
  refused (fun () ->
      execute
        (Request.Message
           { project = "demo"; actor = "ada"; target = "all"; text = "ci.break.v1 malformed" }));
  refused (fun () ->
      execute
        (Request.Message
           {
             project = "demo";
             actor = "ada";
             target = "bob";
             text = "ci.break.v1 main_broken ci-work " ^ commit ^ " private target rejected";
           }));
  let first =
    command ~operation:"ci-break-1"
      [ "break"; "demo"; "rebase_conflict"; "ci-work"; "ada"; "HEAD"; "Conflict in source.txt" ]
  in
  let before = snapshot () in
  assert (
    command ~operation:"ci-break-1"
      [ "break"; "demo"; "rebase_conflict"; "ci-work"; "ada"; "HEAD"; "Conflict in source.txt" ]
    = first);
  assert (snapshot () = before);
  ignore (execute (Request.Claim { project = "demo"; card = "ci-work"; agent = "ada" }));
  let claimed_card =
    List.find (fun (c : Domain.card) -> c.id = "ci-work") (Client.snapshot ()).state.cards
  in
  (match claimed_card.holding with
  | Some h -> assert (h.base_commit = Some commit)
  | None -> failwith "Expected live holding with base_commit");
  List.iter
    (fun kind ->
      ignore
        (command
           [ "break"; "demo"; kind; "ci-work"; "ada"; commit; "Observed failure for " ^ kind ]))
    [
      "post_rebase_fail";
      "main_broken";
      "flaky_check";
      "purge_blocked";
      "boundary_escape";
      "promise_breach";
    ];
  let listed = command [ "breaks"; "demo" ] in
  let open Yojson.Basic.Util in
  assert (listed |> member "count" |> to_int = 7);
  let rows = listed |> member "breaks" |> to_list in
  assert (List.length rows = 7);
  let first_row = List.hd rows in
  assert (first_row |> member "operation" |> to_string = "ci-break-1");
  assert (first_row |> member "kind" |> to_string = "rebase_conflict");
  assert (first_row |> member "card" |> to_string = "ci-work");
  assert (first_row |> member "actor" |> to_string = "ada");
  assert (first_row |> member "commit" |> to_string = commit);
  assert (first_row |> member "detail" |> to_string = "Conflict in source.txt")

let () =
  let cwd = Sys.getcwd () in
  let manifest =
    if Filename.is_relative Sys.argv.(1) then Filename.concat cwd Sys.argv.(1) else Sys.argv.(1)
  in
  let directory = Filename.temp_file "bb-ci-" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove directory)
    (fun () ->
      Unix.chdir directory;
      exercise (Filename.dirname manifest))
