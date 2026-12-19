open Botboard
open Yojson.Basic

type binding = { token : string; provider : string; program : string }

let read file = if Sys.file_exists file then Process.read file else ""
let remove file = if Sys.file_exists file then Sys.remove file

let write file data =
  let tmp = Filename.temp_file ~temp_dir:(Filename.dirname file) "local" ".tmp" in
  Fun.protect
    ~finally:(fun () -> remove tmp)
    (fun () ->
      Process.write tmp data;
      Unix.rename tmp file)

let managed s = String.starts_with ~prefix:"{" s

let parse s =
  let row = from_string s in
  let field key = Util.member key row |> Util.to_string in
  { token = field "token"; provider = field "provider"; program = field "program" }

let path base b = base ^ "." ^ b.token

let send project operation command =
  ignore (Client.execute ~operation (Request.Coordinate (project, command)))

let role project = Role.current (Client.snapshot ()).state project
let matches b (r : Role.t) = b.token = r.token && b.provider = r.provider
let active r = Role.live ~now:(Clock.now ()) r

let register base project provider options =
  let session = Session.select provider options in
  let program = Provider.resolve provider and token = Process.uid () in
  let binding =
    to_string
      (`Assoc
         [ ("program", `String program); ("provider", `String provider); ("token", `String token) ])
  in
  let file = base ^ ".binding" in
  let old = read file in
  if old <> "" && not (managed old) then Fault.conflict "Disable the custom handler first";
  (match role project with
  | Some r when active r -> Fault.conflict "Project already has a live coordinator"
  | _ -> ());
  let pointer = base ^ "." ^ token ^ ".session" in
  Option.iter (write pointer) session;
  write file binding;
  (try send project (Some token) (Role.Register provider)
   with Fault.E (Conflict _ | Invalid _) as ex ->
     remove pointer;
     if old = "" then remove file else write file old;
     raise ex);
  remove (base ^ ".exit")

let manage ~base ~project action args =
  let file = base ^ ".binding" in
  let local () =
    let s = read file in
    if not (managed s) then Fault.conflict "No local AI coordinator";
    parse s
  in
  match (action, args) with
  | "register", provider :: options -> register base project provider options
  | "release", [] ->
      let b = local () in
      (match role project with
      | Some r when matches b r && active r -> send project None (Role.Release b.token)
      | _ -> ());
      remove file;
      remove (path base b ^ ".session")
  | "renew", [] -> send project None (Role.Renew (local ()).token)
  | "reset", [] -> remove (path base (local ()) ^ ".session")
  | _ -> Fault.invalid "See bb coordinator --help"

let status ~base role =
  let raw = read (base ^ ".binding") in
  let local = if managed raw then Some (parse raw) else None in
  match role with
  | None -> `Null
  | Some (r : Role.t) ->
      let owned = match local with Some b -> matches b r | None -> false in
      `Assoc
        [
          ("provider", `String r.provider);
          ("active", `Bool (active r));
          ("expires_at", `Int r.expires);
          ("local", `Bool owned);
          ("session_saved", `Bool (owned && Sys.file_exists (base ^ "." ^ r.token ^ ".session")));
        ]

let rec publish project token key text attempts =
  try send project None (Role.Reply (token, key, text))
  with Fault.E (Conflict _) as e -> (
    let state = (Client.snapshot ()).state in
    match Role.current state project with
    | Some r when r.token = token && active r -> (
        match Role.batch state r with
        | Some (k, _) when k = key && attempts > 0 -> publish project token key text (attempts - 1)
        | Some (k, _) when k = key -> raise e
        | _ -> ())
    | _ -> raise e)

let turn base project b key data =
  let directory = path base b ^ ".work" and file = path base b ^ ".session" in
  if not (Sys.file_exists directory) then Unix.mkdir directory 0o700;
  let session = match read file with "" -> None | id -> Some id in
  let id, text = Provider.ask ~directory ~program:b.program ~provider:b.provider ~session data in
  if String.trim text = "" then Fault.io "Empty response";
  let rec contains i = i >= 0 && (String.sub text i (String.length id) = id || contains (i - 1)) in
  if String.length text > 4096 || contains (String.length text - String.length id) then
    Fault.io "Invalid coordinator response";
  write file id;
  let text = "[" ^ b.provider ^ "] " ^ text in
  publish project b.token key text 2

let run ~base ~project raw =
  let b = parse raw in
  let rec drain () =
    let state = (Client.snapshot ()).state in
    match Role.current state project with
    | Some r when matches b r && active r && read (base ^ ".binding") = raw -> (
        match Role.batch state r with
        | None -> 0
        | Some (key, data) ->
            turn base project b key data;
            drain ())
    | _ -> 3
  in
  try drain () with Fault.E (Conflict _) -> 3 | Fault.E (Invalid _) -> 2 | _ -> 4
