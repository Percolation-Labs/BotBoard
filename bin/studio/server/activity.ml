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
      make card agent
        (check ^ " " ^ outcome ^ " @ " ^ String.sub sha 0 (min 8 (String.length sha)))
  | "acquire" :: p :: card :: agent :: _ :: "file" :: path :: _ when p = project ->
      make card agent ("claimed " ^ path)
  | (("claim" | "finish" | "wait" | "resume" | "hand-back") as action)
    :: p :: card :: agent :: _
    when p = project ->
      make card agent action
  | _ -> None

let read project head =
  let* log =
    Studio_safe.Git.run ~timeout:10.
      [ "log"; "--first-parent"; "-200"; "--format=%H %cI"; "--end-of-options"; head ]
  in
  let rows =
    match log with
    | Error _ -> []
    | Ok raw ->
        String.trim raw |> String.split_on_char '\n'
        |> List.filter_map (fun row ->
            match String.index_opt row ' ' with
            | Some sp when sp > 0 ->
                Some (String.sub row 0 sp, String.sub row (sp + 1) (String.length row - sp - 1))
            | _ -> None)
  in
  if rows = [] then Lwt.return []
  else
    let specs = List.map (fun (oid, _) -> oid ^ ":event.json") rows in
    let+ batch = Studio_safe.Git.cat_file_batch ~timeout:5. specs in
    match batch with
    | Error _ -> []
    | Ok entries ->
        List.fold_left2
          (fun acc (_, date) entry ->
            match entry with
            | Studio_safe.Git.Blob raw ->
                let found = try event project date raw with _ -> None in
                Option.fold ~none:acc ~some:(fun e -> e :: acc) found
            | Missing | Other -> acc)
          [] rows entries
        |> List.rev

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
          let line = String.concat " · " [ date; agent; "commit " ^ sha; i.name ] in
          Some { card; agent; kind = "source.commit"; line }
      | _ -> None
  in
  List.filter_map one records

let combine events records =
  List.stable_sort (fun a b -> String.compare b.line a.line) (events @ commits records)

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

let bump key counts =
  let count = Option.value ~default:0 (List.assoc_opt key counts) in
  (key, count + 1) :: List.remove_assoc key counts

let inventory project head =
  let* log =
    Studio_safe.Git.run ~timeout:15.
      [ "log"; "--first-parent"; "-10000"; "--format=%H"; "--end-of-options"; head ]
  in
  let revisions =
    match log with
    | Error _ -> []
    | Ok raw -> String.split_on_char '\n' (String.trim raw) |> List.filter (( <> ) "")
  in
  if revisions = [] then Lwt.return ([], [], 0, false)
  else
    let specs = List.map (fun rev -> rev ^ ":event.json") revisions in
    let+ batch = Studio_safe.Git.cat_file_batch ~timeout:15. specs in
    match batch with
    | Error _ -> ([], [], List.length revisions, List.length revisions = 10000)
    | Ok entries ->
        let counts, breaks =
          List.fold_left
            (fun (counts, breaks) entry ->
              match entry with
              | Studio_safe.Git.Blob raw -> (
                  try
                    let event = Yojson.Safe.from_string raw in
                    let args = member "request" event |> strings "args" in
                    if Studio_safe.Board_events.request_project args <> project then
                      (counts, breaks)
                    else
                      let breaks =
                        match Studio_safe.Board_events.ci_break_kind args with
                        | None -> breaks
                        | Some kind -> bump kind breaks
                      in
                      let kind = try member "event_kind" event |> to_string with _ -> "" in
                      let kind =
                        if kind = "" then Studio_safe.Board_events.event_kind args else kind
                      in
                      if kind = "" then (counts, breaks) else (bump kind counts, breaks)
                  with _ -> (counts, breaks))
              | Missing | Other -> (counts, breaks))
            ([], []) entries
        in
        (counts, breaks, List.length revisions, List.length revisions = 10000)
