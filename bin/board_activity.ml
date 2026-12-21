open Board_markup

let arguments receipt =
  try rows "args" (Yojson.Basic.from_string (value "request" receipt)) |> List.map string
  with Yojson.Json_error _ -> []

let project = function
  | "project" :: ("register" | "configure") :: p :: _
  | "agent" :: "register" :: p :: _
  | "card" :: "create" :: p :: _ ->
      Some p
  | _ :: p :: _ -> Some p
  | _ -> None

let description = function
  | [ "project"; "register"; p; _; _ ] -> "Created project " ^ p
  | [ "project"; "configure"; _; _; _ ] -> "Updated project configuration"
  | "agent" :: "register" :: _ :: a :: name :: _ -> "Registered or renamed " ^ a ^ " · " ^ name
  | "card" :: "create" :: _ :: c :: title :: _ -> "Created card " ^ c ^ " · " ^ title
  | [ "claim"; _; c; a ] -> a ^ " claimed " ^ c
  | [ "wait"; _; c; a; _; _ ] -> a ^ " paused " ^ c
  | [ "resume"; _; c; a; _ ] -> a ^ " resumed " ^ c
  | [ "finish"; _; c; a; _; _ ] -> a ^ " completed " ^ c
  | [ "hand-back"; _; c; a; _; _ ] -> a ^ " handed back " ^ c
  | [ "acquire"; _; c; a; _; kind; name ] -> a ^ " acquired " ^ kind ^ " " ^ name ^ " · " ^ c
  | [ "evidence"; _; c; a; _; _; check; outcome ] ->
      a ^ " reported " ^ check ^ ": " ^ outcome ^ " · " ^ c
  | [ "say"; _; a; target; _ ] -> a ^ " sent a message to " ^ target
  | args -> if args = [] then "Accepted operation" else String.concat " " args

let render selected receipts =
  let relevant = List.filter (fun r -> project (arguments r) = Some selected) receipts in
  let receipt r =
    "<details class=receipt><summary>"
    ^ escape (description (arguments r))
    ^ "</summary><p class=muted>Operation · "
    ^ code (value "id" r)
    ^ "</p><h5>Accepted request</h5><pre>"
    ^ escape (value "request" r)
    ^ "</pre><h5>Recorded result</h5><pre>"
    ^ escape (Yojson.Basic.pretty_to_string (get "result" r))
    ^ "</pre></details>"
  in
  "<h4>Accepted operations</h4><p class=muted>Newest first. Expand an operation for its receipt \
   and exact result. These are accepted records, not a timestamped event timeline.</p>"
  ^
  if relevant = [] then "<p class=empty>No accepted operations yet.</p>"
  else
    Board_paging.list ~label:"Accepted operations"
      (List.map
         (fun r ->
           (description (arguments r) ^ " " ^ value "id" r ^ " " ^ value "request" r, receipt r))
         relevant)
