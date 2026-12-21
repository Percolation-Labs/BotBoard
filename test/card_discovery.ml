open Botboard
open Yojson.Basic.Util

let execute ?operation request = Client.execute ~operation request
let call request = ignore (execute request)
let actor card agent : Action.actor = { project = "demo"; card; agent }
let holder card agent attempt : Action.holder = { actor = actor card agent; attempt }
let snapshot () = Client.snapshot ()
let card id = List.find (fun (c : Domain.card) -> c.id = id) (snapshot ()).state.cards
let field name json = member name json
let accepted response = match response with Response.Accepted r -> r | _ -> assert false
let attempt response = (accepted response).result |> field "holding" |> field "attempt" |> to_string

let create id =
  call
    (Request.Create
       { project = "demo"; card = id; title = id; acceptance = "Observable"; modules = [ "app" ] })

let rec remove path =
  match (Unix.lstat path).Unix.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun name -> remove (Filename.concat path name)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let setup bundle =
  Unix.putenv "BOTBOARD_TEST_NOW" "1000000";
  call (Request.Init None);
  ignore (Process.git [ "config"; "user.name"; "Discovery test" ]);
  ignore (Process.git [ "config"; "user.email"; "test@localhost" ]);
  Process.write "hello.txt" "hello\n";
  ignore (Process.git [ "add"; "hello.txt" ]);
  ignore (Process.git [ "commit"; "-qm"; "Source" ]);
  Process.write "map.json" {|{"modules":{"app":["hello.txt"],"empty":[]}}|};
  call (Request.Register { project = "demo"; bundle_dir = bundle; map_file = "map.json" });
  List.iter
    (fun id ->
      call (Request.Agent { project = "demo"; id; name = id; model = Some "original-model" }))
    [ "ada"; "ben" ];
  List.iter create [ "z-open"; "a-active"; "b-done" ];
  let first = execute ~operation:"first-claim" (Request.Claim (actor "a-active" "ada")) in
  let h = holder "a-active" "ada" (attempt first) in
  call (Request.Acquire { holder = h; kind = Domain.File; name = "hello.txt" });
  (first, h)

let refused request =
  let before = snapshot () in
  (try
     ignore (execute request);
     failwith "Expected conflict"
   with Fault.E (Fault.Conflict _) -> ());
  assert (snapshot () = before)

let own_claim first h =
  call (Request.Wait (h, "Awaiting review"));
  call (Request.Agent { project = "demo"; id = "ada"; name = "Ada"; model = Some "new-model" });
  Unix.putenv "BOTBOARD_TEST_NOW" "1000010";
  let before = snapshot () in
  let claimed = execute ~operation:"repeat-claim" (Request.Claim h.actor) in
  assert (attempt claimed = attempt first);
  assert ((accepted claimed).operation_id = "repeat-claim");
  let after = snapshot () in
  assert (after.state.cards = before.state.cards);
  assert (after.state.resources = before.state.resources);
  assert (after.board_commit <> before.board_commit);
  assert ((card "a-active").status = Domain.Waiting);
  refused (Request.Claim (actor "a-active" "ben"));
  let replay = execute ~operation:"first-claim" (Request.Claim h.actor) in
  assert (replay = first);
  assert (snapshot () = after);
  call (Request.Resume h);
  let current = card "a-active" in
  ignore (execute (Request.Claim h.actor));
  assert (card "a-active" = current)

let complete id =
  let claim = execute (Request.Claim (actor id "ben")) in
  let h = holder id "ben" (attempt claim) in
  let commit = Process.git [ "rev-parse"; "HEAD" ] in
  call (Request.Evidence { holder = h; commit; check = "fixture"; outcome = Domain.Passed });
  call (Request.Finish (h, commit))

let listed args =
  match Card_listing.run ([ "card"; "list"; "demo" ] @ args) with
  | Some json -> json
  | None -> failwith "Listing not handled"

let ids json =
  json |> field "cards" |> to_list
  |> List.map (fun row -> row |> field "card" |> field "id" |> to_string)

let invalid args =
  try
    ignore (listed args);
    failwith "Expected invalid filter"
  with Fault.E (Fault.Invalid _) -> ()

let suggested args =
  listed args |> field "cards" |> to_list |> List.hd |> field "next_command" |> to_list
  |> List.map to_string

let listing binary =
  complete "b-done";
  let before = snapshot () in
  assert (ids (listed []) = [ "a-active"; "z-open" ]);
  assert (ids (listed [ "--state"; "all" ]) = [ "a-active"; "b-done"; "z-open" ]);
  assert (ids (listed [ "--module"; "app"; "--state"; "doing"; "--agent"; "ada" ]) = [ "a-active" ]);
  assert (ids (listed [ "--agent"; "ben"; "--state"; "all" ]) = []);
  assert (ids (listed [ "--module"; "empty" ]) = []);
  assert (suggested [ "--state"; "open" ] = [ "bb"; "card"; "claim"; "demo"; "z-open"; "<agent>" ]);
  assert (List.nth (suggested [ "--state"; "doing" ]) 2 = "run");
  let done_row = listed [ "--state"; "done" ] |> field "cards" |> to_list |> List.hd in
  assert (field "next_command" done_row = `Null);
  List.iter invalid
    [
      [ "--state"; "missing" ];
      [ "--agent"; "missing" ];
      [ "--module"; "missing" ];
      [ "--state"; "all"; "--state"; "open" ];
      [ "--agent" ];
      [ "--unexpected"; "x" ];
    ];
  let cli = Process.output [ binary; "--json"; "card"; "list"; "demo"; "--state"; "all" ] in
  assert (Yojson.Basic.from_string cli = listed [ "--state"; "all" ]);
  let pretty = Process.output [ binary; "--pretty"; "card"; "list"; "demo" ] in
  assert (
    String.split_on_char '\n' pretty
    |> List.exists (fun line -> String.split_on_char ' ' line |> List.mem "a-active"));
  assert (snapshot () = before);
  refused (Request.Claim (actor "b-done" "ben"))

let takeover first (h : Action.holder) =
  let old = Option.get (card "a-active").holding in
  let expiry = (Option.get old.lease).expires_at in
  Unix.putenv "BOTBOARD_TEST_NOW" (string_of_int expiry);
  assert (List.nth (suggested [ "--state"; "doing" ]) 2 = "renew");
  let claimed = execute ~operation:"expired-own" (Request.Claim h.Action.actor) in
  assert (attempt claimed = "expired-own" && attempt claimed <> attempt first);
  assert ((snapshot ()).state.resources = []);
  let fresh = Option.get (card "a-active").holding in
  assert (fresh.model = Some "new-model");
  assert ((Option.get fresh.lease).expires_at > expiry);
  refused (Request.Renew h);
  Unix.putenv "BOTBOARD_TEST_NOW" (string_of_int (Option.get fresh.lease).expires_at);
  let taken = execute ~operation:"expired-other" (Request.Claim (actor "a-active" "ben")) in
  assert (attempt taken = "expired-other");
  assert ((Option.get (card "a-active").holding).agent = "ben")

(* A legacy fixture is an accepted format-0 snapshot, created only in this disposable Git repo. *)
let rec without_leases = function
  | `Assoc fields ->
      `Assoc
        (fields
        |> List.filter (fun (key, _) -> key <> "lease_seconds" && key <> "expires_at")
        |> List.map (fun (key, value) -> (key, without_leases value)))
  | `List values -> `List (List.map without_leases values)
  | value -> value

let legacy_fixture () =
  let tip = (snapshot ()).board_commit in
  let state = Process.git [ "show"; tip ^ ":state.json" ] |> Yojson.Basic.from_string in
  let payload = without_leases state |> Yojson.Basic.to_string in
  let blob = Process.git ~input:payload [ "hash-object"; "-w"; "--stdin" ] in
  let index = Filename.concat (Sys.getcwd ()) ".git/legacy-index" in
  let env = [ ("GIT_INDEX_FILE", index) ] in
  ignore (Process.git ~env [ "read-tree"; tip ]);
  ignore (Process.git ~env [ "update-index"; "--add"; "--cacheinfo"; "100644"; blob; "state.json" ]);
  let tree = Process.git ~env [ "write-tree" ] in
  let commit = Process.git ~input:"Legacy fixture\n" [ "commit-tree"; tree; "-p"; tip ] in
  ignore (Process.git [ "update-ref"; "refs/heads/botboard"; commit; tip ]);
  Sys.remove index

let legacy () =
  legacy_fixture ();
  let before = card "a-active" in
  assert ((Option.get before.holding).lease = None);
  ignore (execute (Request.Claim (actor "a-active" "ben")));
  assert (card "a-active" = before);
  refused (Request.Claim (actor "a-active" "ada"))

let stage name run =
  try run () with Fault.E error -> failwith (name ^ ": " ^ snd (Fault.explain error))

let () =
  let cwd = Sys.getcwd () in
  let absolute path = if Filename.is_relative path then Filename.concat cwd path else path in
  let binary = absolute Sys.argv.(1) and bundle = Filename.dirname (absolute Sys.argv.(2)) in
  let directory = Filename.temp_file "bb-discovery-" "" in
  Sys.remove directory;
  Unix.mkdir directory 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove directory)
    (fun () ->
      Unix.chdir directory;
      let first, h = stage "setup" (fun () -> setup bundle) in
      stage "own claim" (fun () -> own_claim first h);
      stage "listing" (fun () -> listing binary);
      stage "takeover" (fun () -> takeover first h);
      stage "legacy" legacy)
