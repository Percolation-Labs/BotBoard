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
        | Session.Reject (code, why) -> error code why
        | Yojson.Json_error _ | Yojson.Safe.Util.Type_error _ ->
            error 400 "Invalid JSON body"
        | ex ->
            prerr_endline (Printexc.to_string ex);
            error 503 "Studio unavailable")

(* Availability is independent of view revisions and can never assign a card. *)
let coordinator _ =
  let path = ".bb-runtime/status.json" in
  let unavailable () = error 503 "Coordinator unavailable" in
  try
    let stat = Unix.lstat path in
    if stat.st_kind <> Unix.S_REG || stat.st_size > 262144 then unavailable ()
    else
      let raw = In_channel.with_open_bin path In_channel.input_all in
      let fields = Yojson.Safe.from_string raw |> Yojson.Safe.Util.to_assoc in
      let keys = ["checkedAt";"state";"ready";"waiting";"last"] in
      let body = `Assoc (List.map (fun k -> k,List.assoc k fields) keys) in
      Dream.json ~headers:["Cache-Control","no-store"] (Yojson.Safe.to_string body)
  with Sys_error _ | Unix.Unix_error _ | Not_found | Yojson.Json_error _
     | Yojson.Safe.Util.Type_error _ -> unavailable ()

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
  Dream.router
    [
      Dream.any "/mcp" mcp;
      Dream.get "/v1/coordinator" coordinator;
      Dream.get base get;
      Dream.get (base ^ "/") get;
      Dream.get (base ^ "/search") search;
      Dream.get (base ^ "/events") (fun _ ->
          Events.stream (fun () -> Session.snapshot s));
      Dream.post (base ^ "/:action") post;
      Dream.get "/" (Dream.from_filesystem !assets "index.html");
      Dream.get "/**" (Dream.static !assets);
    ]
