open Lwt.Syntax

let event_kind = function
  | "project" :: "register" :: _ -> "project.registered"
  | "project" :: "configure" :: _ -> "project.configured"
  | "agent" :: "register" :: _ -> "agent.registered"
  | "card" :: "create" :: _ -> "card.created"
  | "claim" :: _ -> "card.claimed"
  | "wait" :: _ -> "card.waited"
  | "resume" :: _ -> "card.resumed"
  | "renew" :: _ -> "lease.renewed"
  | "hand-back" :: _ -> "checkpoint.created"
  | "finish" :: _ -> "card.finished"
  | "acquire" :: _ -> "resource.acquired"
  | "evidence" :: _ -> "check.recorded"
  | "reopen" :: _ -> "card.reopened"
  | "correct-evidence" :: _ -> "evidence.corrected"
  | "coordinator" :: _ -> "coordinator.changed"
  | "say" :: _ -> "message.sent"
  | _ -> ""

let ci_break_kind = function
  | "say" :: _ :: _ :: _ :: body :: _ -> (
      match String.split_on_char ' ' body |> List.filter (( <> ) "") with
      | "ci.break.v1" :: kind :: _
        when List.mem kind
               [
                 "rebase_conflict";
                 "post_rebase_fail";
                 "main_broken";
                 "flaky_check";
                 "purge_blocked";
                 "boundary_escape";
                 "promise_breach";
               ] ->
          Some kind
      | _ -> None)
  | _ -> None

let invalid message = raise (Experiment_types.Invalid message)

let string name json =
  match Yojson.Safe.Util.member name json with
  | `String value -> value
  | _ -> ""

let list name json =
  match Yojson.Safe.Util.member name json with
  | `List rows -> rows
  | _ -> []

let source_oid value =
  List.mem (String.length value) [ 40; 64 ]
  && String.for_all
       (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false)
       value

let process ?(timeout = 30.) root args =
  let command = ("git", Array.of_list ("git" :: args)) in
  Lwt_process.with_process_in ~timeout ~cwd:root ~stdin:`Dev_null
    ~stderr:`Dev_null command (fun process ->
      let output = Buffer.create 4096 in
      let rec read () =
        let* chunk = Lwt_io.read ~count:8192 process#stdout in
        if chunk = "" then Lwt.return_unit
        else if Buffer.length output + String.length chunk > 67_108_864 then
          Lwt.fail
            (Experiment_types.Invalid
               "BotBoard event history exceeds the analysis limit")
        else (Buffer.add_string output chunk; read ())
      in
      let* () = read () in
      let+ status = process#status in
      match status with
      | Unix.WEXITED 0 -> Buffer.contents output |> String.trim
      | _ -> invalid "Git could not read the BotBoard event history")

let batch root input =
  let command = ("git", [| "git"; "cat-file"; "--batch" |]) in
  Lwt_process.with_process ~timeout:60. ~cwd:root ~stderr:`Dev_null command
    (fun process ->
      let output = Buffer.create 65536 in
      let rec read () =
        let* chunk = Lwt_io.read ~count:8192 process#stdout in
        if chunk = "" then Lwt.return_unit
        else if Buffer.length output + String.length chunk > 67_108_864 then (
          process#terminate;
          Lwt.fail
            (Experiment_types.Invalid
               "BotBoard event history exceeds the analysis limit"))
        else (Buffer.add_string output chunk; read ())
      in
      let write =
        Lwt.catch
          (fun () ->
            let* () = Lwt_io.write process#stdin input in
            Lwt_io.close process#stdin)
          (fun _ -> Lwt.return_unit)
      in
      let* () = Lwt.join [ read (); write ] in
      let+ status = process#status in
      match status with
      | Unix.WEXITED 0 -> Buffer.contents output
      | _ -> invalid "Git could not read the BotBoard event history")

let project_models state project =
  let agents =
    list "agents" state
    |> List.filter (fun agent -> string "project" agent = project)
  in
  let declared =
    List.filter (fun agent -> string "model" agent <> "") agents
    |> List.length
  in
  (declared, List.length agents - declared)

let matching_projects root refname =
  let* raw = process root [ "show"; refname ^ ":state.json" ] in
  let state = try Yojson.Safe.from_string raw with _ -> `Null in
  Lwt_list.filter_map_s
    (fun row ->
      let project = string "id" row and source = string "source" row in
      if project = "" || not (source_oid source) then Lwt.return_none
      else
        Lwt.catch
          (fun () ->
            let+ _ = process root [ "cat-file"; "-e"; source ^ "^{commit}" ] in
            let declared, undeclared = project_models state project in
            Some (project, declared, undeclared))
          (fun _ -> Lwt.return_none))
    (list "projects" state)

let request_project args =
  let index =
    match args with
    | ("agent" | "project" | "card") :: _ -> 2
    | "ci" :: _ -> 2
    | _ -> 1
  in
  Option.value (List.nth_opt args index) ~default:""

let event_counts root refname project =
  let* log =
    process ~timeout:60. root
      [ "log"; "--first-parent"; "-10000"; "--format=%H"; refname ]
  in
  let revisions =
    String.split_on_char '\n' log |> List.filter (( <> ) "")
  in
  let input =
    String.concat "" (List.map (fun rev -> rev ^ ":event.json\n") revisions)
  in
  let* raw = batch root input in
  let rec parse offset counts breaks = function
    | [] -> (counts, breaks)
    | _ :: rest ->
        let eol = String.index_from raw offset '\n' in
        let header = String.sub raw offset (eol - offset) in
        (match String.split_on_char ' ' header with
        | [ _; "blob"; bytes ] ->
            let size = int_of_string bytes in
            let body = String.sub raw (eol + 1) size in
            let counts, breaks =
              try
                let event = Yojson.Safe.from_string body in
                let request = Yojson.Safe.Util.member "request" event in
                let args =
                  list "args" request
                  |> List.filter_map (function
                       | `String value -> Some value
                       | _ -> None)
                in
                if request_project args <> project then (counts, breaks)
                else
                  let breaks =
                    match ci_break_kind args with
                    | None -> breaks
                    | Some kind ->
                        (kind, 1 + Option.value ~default:0 (List.assoc_opt kind breaks))
                        :: List.remove_assoc kind breaks
                  in
                  let kind = string "event_kind" event in
                  let kind =
                    if kind = "" then event_kind args else kind
                  in
                  if kind = "" then (counts, breaks)
                  else
                    ( (kind, 1 + Option.value ~default:0 (List.assoc_opt kind counts))
                      :: List.remove_assoc kind counts,
                      breaks )
              with _ -> (counts, breaks)
            in
            parse (eol + size + 2) counts breaks rest
        | [ _; ("tree" | "commit" | "tag"); bytes ] ->
            let size = int_of_string bytes in
            parse (eol + size + 2) counts breaks rest
        | _ -> parse (eol + 1) counts breaks rest)
  in
  let counts, breaks = parse 0 [] [] revisions in
  Lwt.return
    ( List.sort compare counts,
      List.sort compare breaks,
      List.length revisions,
      List.length revisions = 10000 )

let row root refname (project, declared, undeclared) =
  let+ counts, breaks, scanned, truncated = event_counts root refname project in
  let events =
    `List
      (List.map
         (fun (kind, count) ->
           `Assoc [ ("kind", `String kind); ("count", `Int count) ])
         counts)
  in
  let branch = String.split_on_char '/' refname |> List.rev |> List.hd in
  let ci_breaks =
    `List
      (List.map
         (fun (kind, count) ->
           `Assoc [ ("kind", `String kind); ("count", `Int count) ])
         breaks)
  in
  `Assoc
    [
      ("branch", `String branch);
      ("project", `String project);
      ("records_scanned", `Int scanned);
      ("truncated", `Bool truncated);
      ("events", events);
      ("ci_breaks", ci_breaks);
      ("agents_declared", `Int declared);
      ("agents_undeclared", `Int undeclared);
    ]

let read root =
  let* refs =
    process root
      [ "for-each-ref"; "--format=%(refname)"; "refs/remotes/origin" ]
  in
  let refs =
    String.split_on_char '\n' refs |> List.filter (( <> ) "")
  in
  let+ rows =
    Lwt_list.fold_left_s
      (fun rows refname ->
        Lwt.catch
          (fun () ->
            let* projects = matching_projects root refname in
            let+ found = Lwt_list.map_s (row root refname) projects in
            List.rev_append found rows)
          (fun _ -> Lwt.return rows))
      [] refs
  in
  `List (List.rev rows)
