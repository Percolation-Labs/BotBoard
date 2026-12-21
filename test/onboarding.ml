open Botboard

module Json = struct
  include Yojson.Basic.Util

  let parse = Yojson.Basic.from_string
  let encode = Yojson.Basic.to_string
  let obj fields = `Assoc fields
  let arr values = `List values
  let str value = `String value
  let field = member
  let fields = to_assoc
  let string = to_string
  let list = to_list
end

type tools = { bb : string; uf : string; studio : string }

let run ?(env = []) args =
  let result = Process.run ~env args in
  if not (Process.succeeded result) then
    failwith (String.concat " " args ^ "\n" ^ Process.diagnostic result);
  String.trim result.stdout

let bb tools args = run (tools.bb :: "--json" :: args) |> Json.parse
let git args = run ("git" :: args)
let ignore_bb tools args = ignore (bb tools args)
let field name value = Json.field name value
let text name value = Json.string (field name value)

let rec remove path =
  match (Unix.lstat path).Unix.st_kind with
  | Unix.S_DIR ->
      Array.iter (fun name -> remove (Filename.concat path name)) (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let commit title =
  ignore (git [ "add"; "." ]);
  ignore (git [ "commit"; "-qm"; title ]);
  git [ "rev-parse"; "HEAD" ]

let configure tools =
  let files = git [ "ls-files"; "--cached"; "--others"; "--exclude-standard"; "-z" ] in
  let files = String.split_on_char '\000' files |> List.filter (( <> ) "") in
  let config = Json.parse (Process.read ".botboard/project.json") in
  let modules = Json.obj [ ("project", Json.arr (List.map Json.str files)) ] in
  let config =
    Json.obj (("modules", modules) :: List.remove_assoc "modules" (Json.fields config))
  in
  Process.write ".botboard/project.json" (Json.encode config ^ "\n");
  ignore_bb tools [ "project"; "configure" ]

let starter tools bb_first =
  if bb_first then ignore_bb tools [ "init"; "onboarding" ];
  ignore (run [ tools.uf; "init"; "." ]);
  if not bb_first then ignore_bb tools [ "init"; "onboarding" ];
  ignore (git [ "config"; "user.name"; "Onboarding acceptance" ]);
  ignore (git [ "config"; "user.email"; "onboarding@localhost" ]);
  ignore (run [ tools.uf; "build" ]);
  configure tools;
  ignore (commit "Typed starter and project policy");
  let token = run [ tools.uf; "token"; "sam" ] in
  let result =
    run ~env:[ ("UF_TOKEN", token) ] [ tools.uf; "run"; "split"; "--total"; "100"; "--people"; "3" ]
    |> Json.parse
  in
  assert (field "each" result = `Int 33 && field "remainder" result = `Int 1);
  token

let claim tools card agent =
  ignore_bb tools
    [ "card"; "create"; "onboarding"; card; card; "Real installed journey"; "project" ];
  let result = bb tools [ "card"; "claim"; "onboarding"; card; agent ] in
  result |> field "result" |> field "holding" |> text "attempt"

let plan tools phase card agent attempt revision details =
  ignore_bb tools ([ "plan"; phase; "onboarding"; card; agent; attempt; revision ] @ details)

let agreed tools attempt =
  ignore_bb tools [ "agent"; "register"; "onboarding"; "reviewer"; "Independent reviewer" ];
  let reviewer = claim tools "review" "reviewer" in
  let revision = git [ "rev-parse"; "HEAD" ] in
  plan tools "schematic" "delivery" "you" attempt revision [ "Typed UF, durable BB, live Studio" ];
  plan tools "design" "delivery" "you" attempt revision [ "reviewer" ];
  plan tools "agree" "review" "reviewer" reviewer revision [ "Reviewed acceptance boundaries" ];
  plan tools "open" "delivery" "you" attempt revision [ "Review complete" ]

let delivery tools token =
  ignore_bb tools [ "agent"; "guide"; "onboarding"; "you" ];
  let attempt = claim tools "delivery" "you" in
  agreed tools attempt;
  let holder = [ "onboarding"; "delivery"; "you"; attempt ] in
  ignore_bb tools ([ "resource"; "acquire" ] @ holder @ [ "--module"; "project" ]);
  Process.write "functions.ml"
    (Process.read "functions.ml" ^ "\n(* Onboarding: typed source remains the shared contract. *)\n");
  ignore (git [ "add"; "functions.ml" ]);
  ignore_bb tools [ "guard"; "onboarding"; "you" ];
  ignore (commit "Document the typed source boundary");
  ignore_bb tools ([ "card"; "wait" ] @ holder @ [ "Simulated interrupted session" ]);
  let listed = bb tools [ "card"; "list"; "onboarding"; "--agent"; "you" ] in
  assert (List.length (Json.list (field "cards" listed)) = 1);
  ignore_bb tools ([ "card"; "resume" ] @ holder);
  let resumed = bb tools [ "card"; "claim"; "onboarding"; "delivery"; "you" ] in
  assert (resumed |> field "result" |> field "holding" |> text "attempt" = attempt);
  let revision = git [ "rev-parse"; "HEAD" ] in
  ignore
    (run
       ~env:[ ("UF_TOKEN", token) ]
       ((tools.bb :: "--json" :: [ "check"; "run" ])
       @ holder
       @ [ "uf-starter"; "--"; tools.uf; "run"; "split"; "--total"; "100"; "--people"; "3" ]));
  ignore_bb tools ([ "card"; "finish" ] @ holder @ [ revision ]);
  let done_cards = bb tools [ "card"; "list"; "onboarding"; "--state"; "done" ] in
  assert (List.length (Json.list (field "cards" done_cards)) = 1);
  ignore_bb tools [ "board"; "audit"; "onboarding"; "reviewer" ]

let free_port () =
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Fun.protect
    ~finally:(fun () -> Unix.close socket)
    (fun () ->
      Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, 0));
      match Unix.getsockname socket with
      | Unix.ADDR_INET (_, port) -> port
      | _ -> failwith "Expected loopback socket")

let stop pid =
  match Unix.waitpid [ Unix.WNOHANG ] pid with
  | 0, _ ->
      Unix.kill pid Sys.sigterm;
      let rec await remaining =
        match Unix.waitpid [ Unix.WNOHANG ] pid with
        | 0, _ when remaining > 0 ->
            Unix.sleepf 0.1;
            await (remaining - 1)
        | 0, _ ->
            Unix.kill pid Sys.sigkill;
            ignore (Unix.waitpid [] pid)
        | _ -> ()
      in
      await 30
  | _ -> ()

let http port path =
  Process.run
    [
      "curl";
      "--silent";
      "--show-error";
      "--fail";
      "--max-time";
      "1";
      Printf.sprintf "http://127.0.0.1:%d%s" port path;
    ]

let ready port =
  let rec loop remaining =
    let result = http port "/v1/views/local" in
    if Process.succeeded result then result.stdout
    else if remaining = 0 then failwith ("Studio readiness: " ^ Process.diagnostic result)
    else (
      Unix.sleepf 0.1;
      loop (remaining - 1))
  in
  loop 80

let studio tools log_path =
  let port = free_port () in
  let executable = Filename.concat tools.studio "server/main" in
  let argv =
    [|
      executable;
      "--root";
      Sys.getcwd ();
      "--port";
      string_of_int port;
      "--assets";
      Filename.concat tools.studio "dist";
    |]
  in
  let environment =
    Unix.environment () |> Array.to_list
    |> List.filter (fun item -> not (String.starts_with ~prefix:"BB_BIN=" item))
  in
  let environment = Array.of_list (("BB_BIN=" ^ tools.bb) :: environment) in
  let log = Unix.openfile log_path [ Unix.O_CREAT; Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
  let pid =
    Fun.protect
      ~finally:(fun () -> Unix.close log)
      (fun () -> Unix.create_process_env executable argv environment Unix.stdin log log)
  in
  Fun.protect
    ~finally:(fun () -> stop pid)
    (fun () ->
      ignore (Json.parse (ready port));
      let page = http port "/" in
      assert (Process.succeeded page && String.length page.stdout > 100);
      let state = http port "/v1/views/local" in
      assert (Process.succeeded state);
      let value = Json.parse state.stdout in
      assert (text "project" value = "onboarding");
      assert (
        List.exists (fun item -> text "id" item = "card/delivery") (Json.list (field "items" value))))

let prerequisites tools =
  List.iter
    (fun path -> Unix.access path [ Unix.X_OK ])
    [ tools.bb; tools.uf; Filename.concat tools.studio "server/main" ];
  if not (Sys.file_exists (Filename.concat tools.studio "dist/index.html")) then
    failwith "Studio installed assets missing";
  ignore (run [ tools.bb; "--version" ]);
  ignore (run [ tools.uf; "--version" ]);
  ignore (run [ "curl"; "--version" ])

let exercise tools root bb_first =
  let name = if bb_first then "bb-first" else "uf-first" in
  let directory = Filename.concat root name in
  Unix.mkdir directory 0o700;
  Unix.chdir directory;
  let token = starter tools bb_first in
  delivery tools token;
  studio tools (Filename.concat root (name ^ ".log"));
  Printf.printf "%s: typed UF call, resumed BB delivery, installed Studio passed\n%!" name

let () =
  if Array.length Sys.argv <> 4 then failwith "Usage: onboarding BB UF STUDIO_HOME";
  let cwd = Sys.getcwd () in
  let absolute p = if Filename.is_relative p then Filename.concat cwd p else p in
  let tools =
    { bb = absolute Sys.argv.(1); uf = absolute Sys.argv.(2); studio = absolute Sys.argv.(3) }
  in
  prerequisites tools;
  let root = Filename.temp_file "bb-onboarding-" "" in
  Sys.remove root;
  Unix.mkdir root 0o700;
  Fun.protect
    ~finally:(fun () ->
      Unix.chdir cwd;
      remove root)
    (fun () ->
      exercise tools root true;
      exercise tools root false)
