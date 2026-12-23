open Domain

type t = {
  project : string;
  provider : string;
  token : string;
  expires : int;
  cursor : string option;
  answered : string list;
}
(** Git coordination lease. Projected from accepted receipts, newest first. *)

type command =
  | Register of string
  | Renew of string
  | Release of string
  | Reply of string * string * string

let arguments project command =
  "coordinator" :: project
  ::
  (match command with
  | Register provider -> [ "register"; provider ]
  | Renew token -> [ "renew"; token ]
  | Release token -> [ "release"; token ]
  | Reply (token, key, text) -> [ "reply"; token; key; text ])

let record (r : t) =
  Json.obj
    [
      ( "coordinator_v1",
        Json.obj
          [
            ("project", Json.str r.project);
            ("provider", Json.str r.provider);
            ("token", Json.str r.token);
            ("expires", `Int r.expires);
            ("cursor", match r.cursor with None -> `Null | Some s -> Json.str s);
            ("answered", Json.arr (List.map Json.str r.answered));
          ] );
    ]

let decode row =
  let str key = Json.string (Json.field key row) in
  {
    project = str "project";
    provider = str "provider";
    token = str "token";
    expires = Json.integer (Json.field "expires" row);
    cursor = (match Json.field "cursor" row with `Null -> None | x -> Some (Json.string x));
    answered = List.map Json.string (Json.list (Json.field "answered" row));
  }

let current state project =
  let find (r : receipt) =
    match Json.optional "coordinator_v1" (Json.field "result" r.result) with
    | Some row when Json.field "project" row = Json.str project -> Some (decode row)
    | _ -> None
  in
  match List.find_map find state.receipts with Some r when r.expires > 0 -> Some r | _ -> None

let live ~now r = now < r.expires

let relevant project (m : message) =
  m.project = project && m.actor <> "coordinator" && (m.target = "all" || m.target = "coordinator")

let latest messages cursor = List.fold_left (fun _ (m : message) -> Some m.id) cursor messages
let rec take n = function h :: rest when n > 0 -> h :: take (n - 1) rest | _ -> []

let clipped text =
  if String.length text <= 1500 then text
  else
    let rec boundary i =
      if i > 0 && Char.code text.[i] land 192 = 128 then boundary (i - 1) else i
    in
    String.sub text 0 (boundary 1500) ^ "…"

let pending state r =
  let unread =
    List.fold_left
      (fun acc (m : message) ->
        if Some m.id = r.cursor then [] else if relevant r.project m then m :: acc else acc)
      [] state.messages
    |> List.rev |> take 8
  in
  let key (c : card) =
    match
      List.find_opt
        (fun (item : receipt) ->
          let result = Json.field "result" item.result in
          Json.optional "status" result = Some (Json.str "open")
          && Json.optional "project" result = Some (Json.str r.project)
          && Json.optional "id" result = Some (Json.str c.id))
        state.receipts
    with
    | Some item -> item.id
    | None -> c.id
  in
  let cards =
    List.rev state.cards
    |> List.filter_map (fun (c : card) ->
        if c.project = r.project && c.status = Open && c.holding = None then Some (key c, c)
        else None)
  in
  let fresh = List.filter (fun (k, _) -> not (List.mem k r.answered)) cards |> take 8 in
  let answered = List.filter (fun k -> List.mem_assoc k cards) r.answered in
  let next = { r with cursor = latest unread r.cursor; answered = List.map fst fresh @ answered } in
  (fresh, unread, next)

let batch state (r : t) =
  let card (key, (c : card)) =
    Json.obj
      [
        ("event", Json.str key);
        ("card", Json.str c.id);
        ("title", Json.str (clipped c.title));
        ("acceptance", Json.str (clipped c.acceptance));
        ("modules", Json.arr (List.map Json.str (take 16 c.modules)));
      ]
  in
  let message (m : message) =
    Json.obj
      [ ("id", Json.str m.id); ("from", Json.str m.actor); ("text", Json.str (clipped m.text)) ]
  in
  match pending state r with
  | [], [], _ -> None
  | cards, messages, _ ->
      let data =
        Json.obj
          [
            ("project", Json.str r.project);
            ("cards", Json.arr (List.map card cards));
            ("messages", Json.arr (List.map message messages));
          ]
      in
      Some (Digest.to_hex (Digest.string (Json.encode data)), data)

let register state project provider token expires =
  if not (List.mem provider [ "claude"; "codex" ]) then Fault.invalid "Expected claude or codex";
  let agent : agent = { project; id = "coordinator"; name = "Coordinator"; model = None } in
  let agents =
    if List.exists (fun (a : agent) -> a.project = project && a.id = agent.id) state.agents then
      state.agents
    else agent :: state.agents
  in
  let cursor = latest (List.filter (relevant project) state.messages) None in
  ({ state with agents }, record { project; provider; token; expires; cursor; answered = [] })

let publish state r operation key text =
  (match batch state r with
  | Some (expected, _) when key = expected -> ()
  | _ -> Fault.conflict "Coordinator inputs changed");
  if
    String.trim text = ""
    || String.length text > 4096
    || String.exists (fun c -> Char.code c < 32 && c <> '\n' && c <> '\t') text
  then Fault.invalid "Invalid coordinator reply";
  let _, _, next = pending state r in
  let m : message =
    { project = r.project; id = operation; actor = "coordinator"; target = "all"; text }
  in
  ({ state with messages = state.messages @ [ m ] }, record next)

let apply ~operation ~now state project command =
  let expires = now + 86400 in
  let active = match current state project with Some r when live ~now r -> Some r | _ -> None in
  let owner token =
    match active with
    | Some r when r.token = token -> { r with expires }
    | _ -> Fault.conflict "Coordinator lease expired or replaced"
  in
  match command with
  | Register _ when active <> None -> Fault.conflict "Project already has a live coordinator"
  | Register provider -> register state project provider operation expires
  | Renew token -> (state, record (owner token))
  | Release token -> (state, record { (owner token) with expires = 0 })
  | Reply (token, key, text) -> publish state (owner token) operation key text
