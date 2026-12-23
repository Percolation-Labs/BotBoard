open Lwt.Syntax
open Catalog
open Yojson.Safe.Util

type event = { card : string; agent : string; kind : string; line : string }

(* Only activity metadata crosses the Studio boundary. Never forward messages. *)
let event project date raw =
  let record = Yojson.Safe.from_string raw in
  let args = member "request" record |> strings "args" in
  let kind = try member "event_kind" record |> to_string with _ -> "" in
  let make card agent action =
    let action = if kind = "" then action else kind in
    Some
      {
        card;
        agent;
        kind = action;
        line = String.concat " · " [ date; agent; action; card ];
      }
  in
  match args with
  | "evidence" :: p :: card :: agent :: _ :: sha :: check :: outcome :: _
    when p = project ->
      make card agent (check ^ " " ^ outcome ^ " @ " ^ String.sub sha 0 (min 8 (String.length sha)))
  | "acquire" :: p :: card :: agent :: _ :: "file" :: path :: _ when p = project
    ->
      make card agent ("claimed " ^ path)
  | (("claim" | "finish" | "wait" | "resume" | "hand-back") as action)
    :: p :: card :: agent :: _
    when p = project ->
      make card agent action
  | _ -> None

let event_kind args =
  match args with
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

let ci_break_kind args =
  match args with
  | "say" :: _project :: _agent :: _target :: body :: _ ->
      (match String.split_on_char ' ' body |> List.filter (( <> ) "") with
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
               ] -> Some kind
      | _ -> None)
  | _ -> None

let read project head =
  let* log =
    Lwt_process.pread
      ( "git",
        [| "git"; "log"; "--first-parent"; "-200"; "--format=%H %cI"; "--end-of-options"; head |] )
  in
  let rows =
    String.trim log |> String.split_on_char '\n'
    |> List.filter_map (fun row ->
        match String.index_opt row ' ' with
        | Some sp when sp > 0 ->
            Some (String.sub row 0 sp, String.sub row (sp + 1) (String.length row - sp - 1))
        | _ -> None)
  in
  if rows = [] then Lwt.return []
  else
    let input =
      rows |> List.map (fun (oid, _) -> oid ^ ":event.json\n") |> String.concat ""
    in
    let+ batch =
      Lwt_process.pmap ~timeout:5.
        ("git", [| "git"; "cat-file"; "--batch" |])
        input
    in
    let rec parse offset = function
      | [] -> []
      | (_, date) :: rest -> (
          let eol = String.index_from batch offset '\n' in
          let header = String.sub batch offset (eol - offset) in
          match String.split_on_char ' ' header with
          | [ _; "blob"; bytes ] ->
              let size = int_of_string bytes in
              let raw = String.sub batch (eol + 1) size in
              let found = try event project date raw with _ -> None in
              Option.to_list found @ parse (eol + size + 2) rest
          | [ _; ("tree" | "commit" | "tag"); bytes ] ->
              let size = int_of_string bytes in
              parse (eol + size + 2) rest
          | _ -> parse (eol + 1) rest)
    in
    parse 0 rows

let cache = ref (("", ""), [])

let recent project head =
  if fst !cache = (project, head) then Lwt.return (snd !cache)
  else
    Lwt.catch
      (fun () ->
        let+ events = read project head in
        cache := ((project, head), events);
        events)
      (fun _ -> Lwt.return [])

let commits records =
  let one i =
    if section i.id <> "@history" then None
    else
      let lines = String.split_on_char '\n' i.detail in
      let get k = List.find_map (field k) lines |> Option.value ~default:"" in
      let agent = get "Agent:" and card = get "Card:" in
      match String.split_on_char ' ' i.summary with
      | sha :: _ :: date :: _ when agent <> "" && card <> "" ->
          let line =
            String.concat " · " [ date; agent; "commit " ^ sha; i.name ]
          in
          Some { card; agent; kind = "source.commit"; line }
      | _ -> None
  in
  List.filter_map one records

let combine events records =
  List.stable_sort
    (fun a b -> String.compare b.line a.line)
    (events @ commits records)

let annotate events items =
  let decorate i =
    let relevant e = i.id = "card/" ^ e.card || i.id = "agent/" ^ e.agent in
    match List.filter relevant events |> List.take 6 with
    | [] -> i
    | first :: _ as rows ->
        let detail =
          String.concat "\n"
            (i.detail :: "Recent activity" :: List.map (fun e -> e.line) rows)
        in
        { i with detail; summary = i.summary ^ " · " ^ first.line }
  in
  List.map decorate items

let inventory project head =
  let* log =
    Lwt_process.pread
      ( "git",
        [| "git"; "log"; "--first-parent"; "-10000"; "--format=%H"; "--end-of-options"; head |] )
  in
  let revisions =
    String.split_on_char '\n' (String.trim log) |> List.filter (( <> ) "")
  in
  if revisions = [] then Lwt.return ([], [], 0, false)
  else
    let input =
      revisions |> List.map (fun revision -> revision ^ ":event.json\n") |> String.concat ""
    in
    let+ batch =
      Lwt_process.pmap ~timeout:15.
        ("git", [| "git"; "cat-file"; "--batch" |])
        input
    in
    let request_project args =
      let index =
        match args with ("agent" | "project" | "card" | "ci") :: _ -> 2 | _ -> 1
      in
      Option.value (List.nth_opt args index) ~default:""
    in
    let rec parse offset counts breaks = function
      | [] -> (counts, breaks)
      | _revision :: rest -> (
          let eol = String.index_from batch offset '\n' in
          let header = String.sub batch offset (eol - offset) in
          match String.split_on_char ' ' header with
          | [ _; "blob"; bytes ] ->
              let size = int_of_string bytes in
              let raw = String.sub batch (eol + 1) size in
              let counts, breaks =
                try
                  let event = Yojson.Safe.from_string raw in
                  let request = member "request" event in
                  let args = strings "args" request in
                  if request_project args <> project then (counts, breaks)
                  else
                    let breaks =
                      match ci_break_kind args with
                      | None -> breaks
                      | Some kind ->
                          let count =
                            Option.value ~default:0 (List.assoc_opt kind breaks)
                          in
                          (kind, count + 1) :: List.remove_assoc kind breaks
                    in
                    let kind =
                      try member "event_kind" event |> to_string with _ -> ""
                    in
                    let kind = if kind = "" then event_kind args else kind in
                    if kind = "" then (counts, breaks)
                    else
                      let count =
                        Option.value ~default:0 (List.assoc_opt kind counts)
                      in
                      ((kind, count + 1) :: List.remove_assoc kind counts, breaks)
                with _ -> (counts, breaks)
              in
              parse (eol + size + 2) counts breaks rest
          | [ _; ("tree" | "commit" | "tag"); bytes ] ->
              let size = int_of_string bytes in
              parse (eol + size + 2) counts breaks rest
          | _ -> parse (eol + 1) counts breaks rest)
    in
    let counts, breaks = parse 0 [] [] revisions in
    (counts, breaks, List.length revisions, List.length revisions = 10000)
