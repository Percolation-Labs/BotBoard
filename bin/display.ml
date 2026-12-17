let get name = function `Assoc fields -> Option.value ~default:`Null (List.assoc_opt name fields) | _ -> `Null
let text = function `String s -> s | `Int n -> string_of_int n | `Bool b -> string_of_bool b | _ -> ""
let value key j = text (get key j)
let rows = function `List xs -> xs | _ -> []
let field_rows k j = rows (get k j)
let tone = function "open"->"36" | "doing"->"34" | "waiting"->"33" | "done"|"passed"->"32" | "failed"->"31" | _->"2"
let card color j =
 let p=Terminal.paint color in
 let status=value "status" j and holding=get "holding" j in
 let owner=if holding=`Null then "unheld" else value "agent" holding in
 let first="  "^p (tone status) (status^" · "^value "id" j)^"  "^p "1" (value "title" j) in
 let modules=String.concat ", " (List.map text (field_rows "modules" j)) in
 let details=[first;"    "^p "2" (owner^" · "^modules)] in
 let details=if holding=`Null then details else details@["    attempt "^p "36" (value "attempt" holding)] in
 let details=if value "reason" j="" then details else details@["    "^p "2" (value "reason" j)] in
 let details=if get "checkpoint" j=`Null then details else details@["    "^p "2" "checkpoint retained"] in
 String.concat "\n" details
let message color j =
 let p=Terminal.paint color in
 "  "^p "36" (value "actor" j^" → "^value "target" j)^"\n    "^p "0" (value "text" j)
let section color title items =
 "\n"^Terminal.paint color "1" title^"\n"^
 (if items=[] then "  "^Terminal.paint color "2" "Nothing here yet" else String.concat "\n\n" items)^"\n"
let take n xs = List.filteri (fun i _ -> i<n) xs
let evidence color j =
 let p=Terminal.paint color in let outcome=value "outcome" j in
 "  "^p (tone outcome) outcome^"  "^p "0" (value "card" j^" · "^value "check" j)^"  "^p "2" (Terminal.short (value "commit" j))
let project color state project =
 let p=Terminal.paint color in let id=value "id" project in
 let owned xs=List.filter (fun row->value "project" row=id) xs in
 let cards=owned (field_rows "cards" state) in
 let count status=List.length (List.filter (fun c->value "status" c=status) cards) in
 let heading="\n"^p "1;34" id^"  "^p "2" ("finish: "^value "finish_policy" project)^"\n" in
 let counts=Printf.sprintf "  %d open · %d doing · %d waiting · %d done" (count "open") (count "doing") (count "waiting") (count "done") in
 let agents=owned (field_rows "agents" state) |> List.map (value "id") |> String.concat ", " in
 let cards=List.concat_map (fun status->List.filter (fun c->value "status" c=status) cards) ["doing";"waiting";"open";"done"] in
 let ev=owned (field_rows "evidence" state) in
 let messages=owned (field_rows "messages" state) |> List.rev in
 heading^p "2" counts^"\n  "^p "2" ("agents: "^(if agents="" then "none" else agents))^"\n"^
 section color "Cards" (List.map (card color) cards)^
 section color "Recent check results · latest 5" (List.map (evidence color) (take 5 ev))^
 section color "Recent messages · latest 3" (List.map (message color) (take 3 messages))
let status color j =
 let p=Terminal.paint color in let state=get "state" j in
 let projects=field_rows "projects" state in
 p "1;34" "bb / board"^"\n"^p "2" (value "authority" j^" · "^Terminal.short (value "board_commit" j))^"\n"^
 (if projects=[] then "\nNo projects yet. See bb project --help.\n" else String.concat "\n" (List.map (project color state) projects))^
 "\n"^p "2" (Printf.sprintf "%d held resources · inspect raw state with bb --json board status" (List.length (field_rows "resources" state)))^"\n"
let summary color j =
 let p=Terminal.paint color in
 if get "status" j<>`Null then card color j
 else if get "text" j<>`Null then message color j
 else match j with
 | `Assoc fields -> fields |> List.filter_map (fun (key,v)->
   match v with `String _ | `Bool _ | `Int _ -> Some ("  "^p "2" key^"  "^p "0" (text v)) | _ -> None) |> String.concat "\n"
 | _ -> ""
let render ~color ~command j =
 match command with
 | "init"::_ ->
   let p=Terminal.paint color in
   let created=get "git_initialized" j=`Bool true in
   p "32" "✓ Board ready"^"\n  "^p "2" (value "authority" j)^"\n"^
   (if created then "\n  Created a Git repository here. Your files were left untouched.\n  Commit your source before registering a project.\n" else "")^
   "\n  Next: bb board status · bb project --help\n"
 | ["status"] -> status color j
 | ["messages";project] -> Terminal.paint color "1;34" ("bb / messages · "^project)^"\n"^section color "Messages" (List.map (message color) (rows j))
 | _ ->
   let result=if get "result" j=`Null then j else get "result" j in
   let receipt=if value "operation_id" j="" then "" else "\n  operation "^Terminal.paint color "36" (value "operation_id" j) in
   Terminal.paint color "32" (if value "operation_id" j="" then "✓ Done" else "✓ Accepted")^"\n"^summary color result^receipt^"\n"
