type record = {
  operation : string;
  parent : string;
  args : string list;
  attached : Json.t list;
  row : Json.t;
}

let event revision = Json.parse (Store.content (revision ^ ":event.json"))

let initialized revision =
  let fields = Json.fields (event revision) in
  if
    List.length fields <> 2
    || List.assoc_opt "kind" fields <> Some (`String "initialized")
    || List.assoc_opt "format" fields <> Some (`Int 0)
  then Fault.conflict "missing initialization"

let record project parent revision date =
  let event = event revision in
  if Json.string (Json.field "expected_board" event) <> parent then
    Fault.conflict ("discontinuous board at " ^ revision);
  let req = Json.field "request" event in
  let args = List.map Json.string (Json.list (Json.field "args" req)) in
  let attached = Json.list (Json.field "attached" req) in
  let operation = Json.string (Json.field "operation_id" event) in
  let idx = match args with ("agent" | "project" | "card") :: _ -> 2 | _ -> 1 in
  match List.nth_opt args idx with
  | None -> Fault.conflict ("malformed board request at " ^ operation)
  | Some id when id <> project -> None
  | Some _ ->
      let row =
        Json.obj
          [
            ("board", Json.str revision);
            ("date", Json.str date);
            ("operation", Json.str operation);
            ("args", Json.arr (List.map Json.str args));
            ("attached", Json.arr attached);
          ]
      in
      Some { operation; parent; args; attached; row }

let read_at ~project ~tip =
  let history =
    Process.git [ "log"; "--reverse"; "--first-parent"; "--format=%H %cI"; tip ]
    |> String.split_on_char '\n'
    |> List.filter (( <> ) "")
    |> List.map (fun line ->
        match String.split_on_char ' ' line with
        | [ revision; date ] -> (revision, date)
        | _ -> Fault.conflict "malformed board history entry")
  in
  match history with
  | [] -> Fault.conflict "missing initialization"
  | (first, _) :: rest ->
      initialized first;
      let _, records =
        List.fold_left
          (fun (parent, rows) (revision, date) ->
            let rows =
              match record project parent revision date with
              | None -> rows
              | Some row -> row :: rows
            in
            (revision, rows))
          (first, []) rest
      in
      Array.of_list (List.rev records)

let read project =
  let store = Store.connect () in
  let tip =
    match Store.read store with
    | Some (tip, _) -> tip
    | None -> Fault.invalid "No board; run bb init first"
  in
  (Store.authority store, read_at ~project ~tip)
