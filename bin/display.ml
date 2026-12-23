let get name = function
  | `Assoc fields -> Option.value ~default:`Null (List.assoc_opt name fields)
  | _ -> `Null

let text = function
  | `String s -> s
  | `Int n -> string_of_int n
  | `Bool b -> string_of_bool b
  | _ -> ""

let value key j = text (get key j)
let rows = function `List xs -> xs | _ -> []
let field_rows k j = rows (get k j)

let tone = function
  | "open" -> "36"
  | "doing" -> "34"
  | "waiting" -> "33"
  | "done" | "passed" -> "32"
  | "failed" -> "31"
  | _ -> "2"

let symbol = function "open" -> "○" | "doing" -> "●" | "waiting" -> "◌" | "done" -> "✓" | _ -> "·"

let card_reason j =
  let reason = value "reason" j in
  if String.starts_with ~prefix:"delivered " reason then
    "delivered " ^ Terminal.short (String.sub reason 10 (String.length reason - 10))
  else reason

let expiry p holding =
  match get "expires_at" holding with
  | `Int t ->
      let u = Unix.gmtime (float_of_int t) in
      p "2"
        (Printf.sprintf "  lease until %04d-%02d-%02dT%02d:%02d:%02dZ" (u.tm_year + 1900)
           (u.tm_mon + 1) u.tm_mday u.tm_hour u.tm_min u.tm_sec)
  | _ -> ""

let card color j =
  let p = Terminal.paint color in
  let status = value "status" j and holding = get "holding" j in
  let owner = if holding = `Null then "unheld" else "@" ^ value "agent" holding in
  let title = Terminal.wrap ~width:(Terminal.width () - 8) (value "title" j) in
  let title = match title with [] -> [ "" ] | xs -> xs in
  let first = "  " ^ p (tone status) (symbol status) ^ "  " ^ p "1" (List.hd title) in
  let continuation = List.map (fun line -> "     " ^ p "1" line) (List.tl title) in
  let modules = String.concat ", " (List.map text (field_rows "modules" j)) in
  let details =
    [
      "     "
      ^ p "36" (value "id" j)
      ^ "  "
      ^ p (tone status) status
      ^ "  "
      ^ p "2" (modules ^ " · " ^ owner);
    ]
  in
  let details =
    if holding = `Null then details
    else
      details
      @ [
          "     " ^ p "2" "attempt "
          ^ p "36" (value "attempt" holding)
          ^ " · model "
          ^ (if value "model" holding = "" then "undeclared" else value "model" holding)
          ^ expiry p holding;
        ]
  in
  let reason = card_reason j in
  let details =
    if reason = "" then details
    else
      details
      @ List.map
          (fun line -> "     " ^ p "2" line)
          (Terminal.wrap ~width:(Terminal.width () - 8) reason)
  in
  let details =
    if get "checkpoint" j = `Null then details
    else details @ [ "     " ^ p "2" "↳ checkpoint retained" ]
  in
  String.concat "\n" ((first :: continuation) @ details)

let message color j =
  let p = Terminal.paint color in
  let lines = Terminal.wrap ~width:(Terminal.width () - 8) (value "text" j) in
  "  "
  ^ p "36" (value "actor" j ^ " → " ^ value "target" j)
  ^ "\n"
  ^ String.concat "\n" (List.map (fun line -> "     " ^ p "0" line) lines)

let section color title items =
  let p = Terminal.paint color in
  "\n  " ^ p "1" title ^ " "
  ^ p "2" (Terminal.rule (Terminal.width () - String.length title - 5))
  ^ "\n\n"
  ^ (if items = [] then "     " ^ p "2" "Nothing here yet" else String.concat "\n\n" items)
  ^ "\n"

let take n xs = List.filteri (fun i _ -> i < n) xs

let evidence color j =
  let p = Terminal.paint color in
  let outcome = value "outcome" j in
  "  "
  ^ p (tone outcome) outcome
  ^ "  "
  ^ p "0" (value "card" j ^ " · " ^ value "check" j)
  ^ "  "
  ^ p "2" (Terminal.short (value "commit" j))

let project color state project =
  let p = Terminal.paint color in
  let id = value "id" project in
  let owned xs = List.filter (fun row -> value "project" row = id) xs in
  let cards = owned (field_rows "cards" state) in
  let count status = List.length (List.filter (fun c -> value "status" c = status) cards) in
  let heading =
    "\n  " ^ p "1;34" id ^ "  " ^ p "2" ("finish: " ^ value "finish_policy" project) ^ "\n"
  in
  let counts =
    List.map
      (fun status ->
        let n = count status in
        p (if n = 0 then "2" else tone status) (Printf.sprintf "%s %d %s" (symbol status) n status))
      [ "open"; "doing"; "waiting"; "done" ]
    |> String.concat "    "
  in
  let agents =
    owned (field_rows "agents" state)
    |> List.map (fun a ->
        value "id" a ^ " (" ^ (if value "model" a = "" then "undeclared" else value "model" a) ^ ")")
    |> String.concat ", "
  in
  let cards =
    List.concat_map
      (fun status -> List.filter (fun c -> value "status" c = status) cards)
      [ "doing"; "waiting"; "open"; "done" ]
  in
  let ev = owned (field_rows "evidence" state) in
  let messages = owned (field_rows "messages" state) |> List.rev in
  heading ^ "  " ^ counts ^ "\n  "
  ^ p "2" ("agents: " ^ if agents = "" then "none" else agents)
  ^ "\n"
  ^ section color "Cards" (List.map (card color) cards)
  ^ section color "Recent check results · latest 5" (List.map (evidence color) (take 5 ev))
  ^ section color "Recent messages · latest 3" (List.map (message color) (take 3 messages))

let status color j =
  let p = Terminal.paint color in
  let state = get "state" j in
  let projects = field_rows "projects" state in
  "\n  " ^ p "34" "╭─ " ^ p "1;34" "bb / board "
  ^ p "34" (Terminal.rule (Terminal.width () - 18))
  ^ "\n" ^ "  " ^ p "34" "│  "
  ^ p "2" (value "authority" j ^ " · " ^ Terminal.short (value "board_commit" j))
  ^ "\n" ^ "  "
  ^ p "34" ("╰" ^ Terminal.rule (Terminal.width () - 5))
  ^ "\n"
  ^ (if projects = [] then "\nNo projects yet. See bb project --help.\n"
     else String.concat "\n" (List.map (project color state) projects))
  ^ "\n  "
  ^ p "2"
      (Printf.sprintf "%d held resources · bb board open for the HTML view"
         (List.length (field_rows "resources" state)))
  ^ "\n"

let summary color j =
  let p = Terminal.paint color in
  if get "status" j <> `Null then card color j
  else if get "text" j <> `Null then message color j
  else
    match j with
    | `Assoc fields ->
        fields
        |> List.filter_map (fun (key, v) ->
            match v with
            | `String _ | `Bool _ | `Int _ -> Some ("  " ^ p "2" key ^ "  " ^ p "0" (text v))
            | _ -> None)
        |> String.concat "\n"
    | _ -> ""

let guide_argv row = String.concat " " (List.map (fun x -> Filename.quote (text x)) (rows row))

let guide_rules color row =
  let p = Terminal.paint color in
  let agreement = get "agreement" row in
  let details =
    if value "status" agreement = "declared" then value "text" agreement
    else "Working agreement: " ^ value "status" agreement ^ " — " ^ value "notice" agreement
  in
  p "2" ("policy " ^ value "bundle" row)
  ^ "\n     "
  ^ p "0" (guide_argv (get "read_manifest" row))
  ^ "\n" ^ p "0" details

let guide_work color row =
  let p = Terminal.paint color in
  card color (get "card" row)
  ^ "\n     "
  ^ p "0" ("acceptance: " ^ value "acceptance" (get "card" row))
  ^ "\n     "
  ^ guide_rules color (get "instructions" row)
  ^ "\n     "
  ^ p "2" ("finish: " ^ value "finish_policy" row)
  ^ "\n     "
  ^ p "0"
      ("permitted files: " ^ String.concat ", " (List.map text (field_rows "permitted_files" row)))
  ^ "\n     "
  ^ p "0" ("suggested: " ^ guide_argv (get "next_command" row))

let guide_peer color row =
  let p = Terminal.paint color in
  let files = List.map text (field_rows "files" row) in
  let held = if files = [] then "no held files" else String.concat ", " files in
  let base = value "base_commit" row in
  "  "
  ^ p "36" ("@" ^ value "agent" row)
  ^ "  "
  ^ p "1" (value "card" row)
  ^ "  "
  ^ p "2" (if base = "" then "" else "base " ^ Terminal.short base)
  ^ "\n     " ^ p "0" held

let guide color j =
  let p = Terminal.paint color in
  let resource row = p "0" (value "kind" row ^ " " ^ value "name" row ^ " · " ^ value "card" row) in
  let peers = field_rows "active_peers" j in
  let breaks = field_rows "recent_ci_breaks" j in
  p "1;34" ("bb / guide · " ^ value "project" j ^ " / " ^ value "agent" j)
  ^ "\n  "
  ^ p "2" (value "authority" j ^ " · " ^ value "board_commit" j)
  ^ "\n  Model: "
  ^ (if value "model" j = "" then "undeclared" else value "model" j)
  ^ "\n  " ^ value "model_notice" j ^ "\n  "
  ^ guide_argv (get "model_command" j)
  ^ "\n\n  current project "
  ^ guide_rules color (get "project_instructions" j)
  ^ "\n"
  ^ section color "Your active work" (List.map (guide_work color) (field_rows "work" j))
  ^ section color "Your held resources" (List.map resource (field_rows "resources" j))
  ^ (if peers = [] then "" else section color "Active peers" (List.map (guide_peer color) peers))
  ^ (if breaks = [] then ""
     else section color "Recent CI breaks" (List.map (Ci_display.entry color) breaks))
  ^ section color "Reported checks · inspect exact commits"
      (List.map (evidence color) (field_rows "evidence" j))
  ^ section color
      ("Recent messages · "
      ^ string_of_int (List.length (field_rows "messages" j))
      ^ " of " ^ value "message_count" j)
      (List.map
         (fun m -> message color m ^ "\n     " ^ p "2" ("message " ^ value "id" m))
         (field_rows "messages" j))
  ^ "\n  "
  ^ p "0" (guide_argv (get "message_history" j))
  ^ "\n\n  "
  ^ p "2" (value "notice" j)
  ^ "\n"

let render ~color ~command j =
  match command with
  | "card" :: "list" :: _ -> Card_list.render ~color j
  | [ "ci"; "breaks"; _ ] -> Ci_display.render ~color j
  | "guard" :: _ -> Ci_display.guard ~color j
  | [ "agent"; "guide"; _; _ ] -> guide color j
  | "init" :: _ | "project" :: "init" :: _ ->
      let p = Terminal.paint color in
      let created = get "git_initialized" j = `Bool true in
      p "32"
        (if value "project" j = "" then "✓ Board ready"
         else "✓ Project ready · " ^ value "project" j)
      ^ "\n  "
      ^ p "2" (value "authority" j)
      ^ "\n"
      ^ (if created then "\n  Created a Git repository here.\n" else "")
      ^ (if get "source_initialized" j = `Bool true then
           "  Created an empty source root; existing files and staged work are unchanged.\n"
         else "")
      ^ "\n  Next: "
      ^ (if value "next" j = "" then "bb board status · bb project --help" else value "next" j)
      ^ "\n"
  | [ "status" ] -> status color j
  | "audit" :: _ -> Ci_display.audit ~color j
  | [ "messages"; project ] ->
      Terminal.paint color "1;34" ("bb / messages · " ^ project)
      ^ "\n"
      ^ section color "Messages" (List.map (message color) (rows j))
  | _ ->
      let result = if get "result" j = `Null then j else get "result" j in
      let receipt =
        if value "operation_id" j = "" then ""
        else "\n  operation " ^ Terminal.paint color "36" (value "operation_id" j)
      in
      Terminal.paint color "32" (if value "operation_id" j = "" then "✓ Done" else "✓ Accepted")
      ^ "\n" ^ summary color result ^ receipt ^ "\n"
