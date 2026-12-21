open Lwt.Syntax
open Catalog
open Yojson.Safe.Util

type event = { card : string; agent : string; line : string }

(* Only activity metadata crosses the Studio boundary. Never forward messages. *)
let event project date raw =
  let args = Yojson.Safe.from_string raw |> member "request" |> strings "args" in
  let make card agent action =
    Some { card; agent; line = String.concat " · " [date; agent; action; card] }
  in
  match args with
  | "evidence" :: p :: card :: agent :: _ :: sha :: check :: outcome :: _ when p=project ->
      make card agent (check ^ " " ^ outcome ^ " @ " ^ String.sub sha 0 8)
  | "acquire" :: p :: card :: agent :: _ :: "file" :: path :: _ when p=project ->
      make card agent ("claimed " ^ path)
  | (("claim" | "finish" | "wait" | "resume" | "hand-back") as action)
    :: p :: card :: agent :: _ when p=project -> make card agent action
  | _ -> None

let read project head =
  let* log = Lwt_process.pread
    ("git", [|"git"; "log"; "--first-parent"; "-200"; "--format=%H %cI"; head|]) in
  let rows = String.trim log |> String.split_on_char '\n' in
  let input = rows |> List.map (fun row -> String.sub row 0 40 ^ ":event.json\n")
    |> String.concat "" in
  let+ batch = Lwt_process.pmap ~timeout:5.
    ("git", [|"git"; "cat-file"; "--batch"|]) input in
  let rec parse offset = function
    | [] -> []
    | row :: rest ->
        let eol = String.index_from batch offset '\n' in
        let header = String.sub batch offset (eol-offset) in
        match String.split_on_char ' ' header with
        | [_; "blob"; bytes] ->
            let size = int_of_string bytes in
            let raw = String.sub batch (eol+1) size in
            let date = String.sub row 41 (String.length row - 41) in
            let found = try event project date raw with _ -> None in
            Option.to_list found @ parse (eol+size+2) rest
        | _ -> parse (eol+1) rest
  in parse 0 rows

let cache = ref (("", ""), [])

let recent project head =
  if fst !cache = (project,head) then Lwt.return (snd !cache)
  else Lwt.catch (fun () ->
    let+ events = read project head in
    cache := ((project,head), events);
    events) (fun _ -> Lwt.return [])

let commits records =
  let one i =
    if section i.id <> "@history" then None
    else
      let lines = String.split_on_char '\n' i.detail in
      let get k = List.find_map (field k) lines |> Option.value ~default:"" in
      let agent = get "Agent:" and card = get "Card:" in
      match String.split_on_char ' ' i.summary with
      | sha :: _ :: date :: _ when agent <> "" && card <> "" ->
          let line = String.concat " · " [date; agent; "commit " ^ sha; i.name] in
          Some {card; agent; line}
      | _ -> None
  in List.filter_map one records

let combine events records =
  List.stable_sort (fun a b -> String.compare b.line a.line) (events @ commits records)

let annotate events items =
  let decorate i =
    let relevant e = i.id = "card/" ^ e.card || i.id = "agent/" ^ e.agent in
    match List.filter relevant events |> List.take 6 with
    | [] -> i
    | first :: _ as rows ->
        let detail = String.concat "\n" (i.detail :: "Recent activity" ::
          List.map (fun e -> e.line) rows) in
        { i with detail; summary = i.summary ^ " · " ^ first.line }
  in List.map decorate items
