open Botboard

let field = Yojson.Basic.Util.member
let text = Yojson.Basic.Util.to_string
let check condition message = if not condition then failwith message
let call args = Client.run ~operation:None args
let git args = Process.git args
let guide () = call [ "agent"; "guide"; "demo"; "you" ]
let agreement rules = field "agreement" rules
let current guide = agreement (field "project_instructions" guide)

let pinned guide =
  let work = field "work" guide |> Yojson.Basic.Util.to_list |> List.hd in
  agreement (field "instructions" work)

let exercise () =
  ignore (Project_setup.run ~operation:None [ "init"; "demo" ]);
  ignore (git [ "config"; "user.name"; "Test" ]);
  ignore (git [ "config"; "user.email"; "test@localhost" ]);
  ignore (git [ "add"; "." ]);
  ignore (git [ "commit"; "-qm"; "Scaffold" ]);
  ignore (call [ "card"; "create"; "demo"; "work"; "Work"; "Working agreement"; "project" ]);
  ignore (call [ "claim"; "demo"; "work"; "you" ]);
  let before = guide () in
  check (field "status" (current before) = `String "declared") "default agreement missing";
  Process.write ".botboard/bundle/agreement.md" "Different publication authority\n";
  ignore (Project_setup.run ~operation:None [ "project"; "configure" ]);
  let after = guide () in
  check (pinned after = pinned before) "attempt agreement changed with project";
  check
    (field "text" (current after) = `String "Different publication authority\n")
    "current agreement stale";
  let manifest_path = ".botboard/bundle/manifest.json" in
  let manifest = Process.read manifest_path |> Yojson.Basic.from_string in
  let fields = Yojson.Basic.Util.to_assoc manifest in
  let set fields = Process.write manifest_path (Yojson.Basic.to_string (`Assoc fields)) in
  set (List.remove_assoc "agreement" fields);
  ignore (Project_setup.run ~operation:None [ "project"; "configure" ]);
  check (field "status" (current (guide ())) = `String "not_declared") "legacy policy inferred";
  set (("agreement", `String "missing.md") :: List.remove_assoc "agreement" fields);
  ignore (Project_setup.run ~operation:None [ "project"; "configure" ]);
  let refs = git [ "show-ref" ] and index = Process.read ".git/index" in
  let invalid = current (guide ()) in
  check (field "status" invalid = `String "invalid") "bad declaration hidden";
  check (String.length (text (field "notice" invalid)) > 0) "missing diagnostic";
  check (refs = git [ "show-ref" ]) "guide changed refs";
  check (index = Process.read ".git/index") "guide changed index"

let () =
  let original = Sys.getcwd () in
  let path = Filename.temp_file "bb-agreement-" "" in
  Sys.remove path;
  Unix.mkdir path 0o700;
  Fun.protect
    ~finally:(fun () ->
      Sys.chdir original;
      ignore (Process.run [ "rm"; "-rf"; path ]))
    (fun () ->
      Sys.chdir path;
      (try exercise ()
       with Fault.E error ->
         let _, message = Fault.explain error in
         failwith message);
      print_endline "Working agreement pins and read-only diagnostics passed")
