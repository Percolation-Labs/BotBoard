open Lwt.Syntax

let base = "/v1/views/local"
let host = ref "127.0.0.1:7340"
let assets = ref "dist"

let configure ~port ~assets:directory =
  host := "127.0.0.1:" ^ string_of_int port;
  assets := directory

let error code reason =
  Dream.json ~code
    (Yojson.Safe.to_string (`Assoc [ ("error", `String reason) ]))

let permitted token req =
  let is k v = Dream.header req k = Some v in
  let origin = is "Origin" ("http://" ^ !host) in
  let local = Dream.header req "Origin" = None in
  let read = Dream.method_ req = `GET in
  let bearer = is "Authorization" ("Bearer " ^ token) in
  is "Host" !host
  && (match Dream.header req "Sec-Fetch-Site" with
    | Some "cross-site" -> false
    | _ -> true)
  &&
  if Dream.header req "Authorization" <> None then local && bearer
  else if read then origin || local
  else origin && is "X-Studio" "1"

let protect token handler req =
  if not (permitted token req) then error 403 "Forbidden"
  else
    Lwt.catch
      (fun () -> handler req)
      (function
        | Lwt_unix.Timeout -> error 408 "Request body timed out"
        | Repository.Invalid why -> error 400 why
        | Studio_observatory.Invalid why -> error 400 why
        | Session.Reject (code, why) -> error code why
        | Yojson.Json_error _ | Yojson.Safe.Util.Type_error _ ->
            error 400 "Invalid JSON body"
        | ex ->
            prerr_endline (Printexc.to_string ex);
            error 503 "Studio unavailable")

(* Availability is independent of view revisions and can never assign a card. *)
let coordinator _ =
  let unavailable () = error 503 "Coordinator unavailable" in
  let offline () =
    Dream.json ~headers:[ ("Cache-Control", "no-store") ] {|{"state":"offline"}|}
  in
  let path = ".bb-runtime/status.json" in
  match
    try Some (Unix.lstat path)
    with Unix.Unix_error (Unix.ENOENT, _, _) -> None
  with
  | None -> offline ()
  | Some _ -> (
      match Studio_safe.Fs.read_regular_capped ~limit:262144 path with
      | None -> unavailable ()
      | Some raw -> (
          try
            let fields = Yojson.Safe.from_string raw |> Yojson.Safe.Util.to_assoc in
            let keys = [ "checkedAt"; "state"; "ready"; "waiting"; "last" ] in
            let body = `Assoc (List.map (fun k -> (k, List.assoc k fields)) keys) in
            Dream.json ~headers:[ ("Cache-Control", "no-store") ] (Yojson.Safe.to_string body)
          with Not_found | Yojson.Json_error _ | Yojson.Safe.Util.Type_error _ -> unavailable ()))

let router (s : Session.t) mcp =
  let get _ = Dream.json (Session.snapshot s) in
  let search req =
    let query = Option.value ~default:"" (Dream.query req "q") in
    let hits = Catalog.search s.items query in
    Dream.json (Yojson.Safe.to_string (`List (List.map Catalog.json hits)))
  in
  let post req =
    let* raw = Body.read ~limit:16384 req in
    match raw with
    | None -> error 413 "Command too large"
    | Some raw ->
        let action = Dream.param req "action" in
        let body = Yojson.Safe.from_string raw in
        let* result = Cards.handle s action body in
        Dream.json result
  in
  let event_audit _ =
    let* board = Runner.read s.project in
    let head =
      Yojson.Safe.Util.member "board_commit" board |> Yojson.Safe.Util.to_string
    in
    let* counts, breaks, scanned, truncated = Activity.inventory s.project head in
    let kinds =
      [
        "project.registered";
        "project.configured";
        "agent.registered";
        "card.created";
        "card.claimed";
        "card.waited";
        "card.resumed";
        "lease.renewed";
        "checkpoint.created";
        "card.finished";
        "resource.acquired";
        "check.recorded";
        "card.reopened";
        "evidence.corrected";
        "coordinator.changed";
        "message.sent";
      ]
    in
    let count kind = Option.value ~default:0 (List.assoc_opt kind counts) in
    let agents =
      Yojson.Safe.Util.member "agents" (Yojson.Safe.Util.member "state" board)
      |> Yojson.Safe.Util.to_list
      |> List.filter (fun agent ->
          Yojson.Safe.Util.member "project" agent = `String s.project)
    in
    let model agent =
      match Yojson.Safe.Util.member "model" agent with
      | `String value when String.trim value <> "" -> value
      | _ -> "undeclared"
    in
    let model_rows =
      List.map
        (fun agent ->
          `Assoc
            [
              ("agent", Yojson.Safe.Util.member "id" agent);
              ("model", `String (model agent));
            ])
        agents
    in
    let declared =
      List.filter (fun agent -> model agent <> "undeclared") agents
      |> List.length
    in
    let known =
      `List
        (List.map
           (fun kind ->
             `Assoc [ ("kind", `String kind); ("count", `Int (count kind)) ])
           kinds)
    in
    let ci_breaks =
      `List
        (List.map
           (fun (kind, value) ->
             `Assoc [ ("kind", `String kind); ("count", `Int value) ])
           (List.sort compare breaks))
    in
    Yojson.Safe.to_string
      (`Assoc
         [
           ("board", `String head);
           ("project", `String s.project);
           ("events", known);
           ("ci_breaks", ci_breaks);
           ("records_scanned", `Int scanned);
           ("truncated", `Bool truncated);
           ( "agent_models",
             `Assoc
               [
                 ("declared", `Int declared);
                 ("undeclared", `Int (List.length agents - declared));
                 ("agents", `List model_rows);
               ] );
           ( "unavailable",
             `List
               (List.map
                  (fun value -> `String value)
                  [
                    "unrecorded guard refusals";
                    "unrecorded push refusals";
                    "check.duration";
                    "shared-tree failure";
                    "escaped defect";
                    "unrecorded human intervention";
                  ]) );
           ( "derived",
             `List
               (List.map
                  (fun value -> `String value)
                  [
                    "source commits and changed paths from Git";
                    "surface misses from card scope and source diffs";
                    "candidate fixes and reverts from commit messages";
                  ]) );
         ])
    |> Dream.json
  in
  let clone req =
    let* raw = Body.read ~limit:2048 req in
    match raw with
    | None -> error 413 "Request too large"
    | Some raw -> (
        let body = Yojson.Safe.from_string raw in
        match body with
        | `Assoc fields
          when List.for_all (fun (key, _) -> List.mem key [ "url"; "refresh" ]) fields -> (
            match (List.assoc_opt "url" fields, List.assoc_opt "refresh" fields) with
            | Some (`String url), None | Some (`String url), Some (`Bool false) ->
                let* report = Studio_observatory.clone url in
                Dream.json (Yojson.Safe.to_string report)
            | Some (`String url), Some (`Bool true) ->
                let* report = Studio_observatory.clone ~refresh:true url in
                Dream.json (Yojson.Safe.to_string report)
            | _ ->
                error 400
                  "Expected {\"url\":\"https://github.com/owner/repository\",\"refresh\":true|false}")
        | _ ->
            error 400
              "Expected {\"url\":\"https://github.com/owner/repository\"}")
  in
  let local_analysis _ =
    let* report = Studio_observatory.analyze_local "." in
    Dream.json (Yojson.Safe.to_string report)
  in
  Dream.router
    [
      Dream.any "/mcp" mcp;
      Dream.get "/v1/coordinator" coordinator;
      Dream.get "/v1/experiment/self" event_audit;
      Dream.get "/v1/experiment/local" local_analysis;
      Dream.post "/v1/experiment/clone" clone;
      Dream.get base get;
      Dream.get (base ^ "/") get;
      Dream.get (base ^ "/search") search;
      Dream.get (base ^ "/events") (fun _ ->
          Events.stream (fun () -> Session.snapshot s));
      Dream.post (base ^ "/:action") post;
      Dream.get "/" (Dream.from_filesystem !assets "index.html");
      Dream.get "/**" (Dream.static !assets);
    ]
