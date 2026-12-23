let get name = function
  | `Assoc fields -> Option.value ~default:`Null (List.assoc_opt name fields)
  | _ -> `Null

let text = function `String s -> s | `Int n -> string_of_int n | _ -> ""
let value key j = text (get key j)
let rows = function `List xs -> xs | _ -> []

let entry color j =
  let p = Terminal.paint color in
  "  "
  ^ p "31" (value "kind" j)
  ^ "  "
  ^ p "36" (value "card" j)
  ^ "  "
  ^ p "2" (value "actor" j ^ " · " ^ Terminal.short (value "commit" j))
  ^ "\n     "
  ^ p "0" (value "detail" j)

let render ~color j =
  let p = Terminal.paint color in
  let items = rows (get "breaks" j) in
  let header =
    p "1;34" ("bb / ci breaks · " ^ value "project" j) ^ "  " ^ p "2" (value "count" j)
  in
  if items = [] then header ^ "\n  " ^ p "2" "No CI breaks recorded\n"
  else header ^ "\n\n" ^ String.concat "\n\n" (List.map (entry color) items) ^ "\n"

let audit ~color j =
  let p = Terminal.paint color in
  let reviewers =
    match List.map text (rows (get "reviewers" j)) with [] -> "none" | xs -> String.concat ", " xs
  in
  let retracted = rows (get "retracted" j) in
  let retracted_line =
    if retracted = [] then ""
    else "\n  " ^ p "2" "retracted  " ^ p "0" (String.concat ", " (List.map text retracted))
  in
  let breaks = rows (get "ci_breaks" j) in
  let breaks_line =
    if breaks = [] then ""
    else "\n  " ^ p "2" "ci_breaks  " ^ p "33" (string_of_int (List.length breaks))
  in
  p "32" ("✓ Audit passed · " ^ value "project" j)
  ^ "\n  "
  ^ p "2" (value "authority" j)
  ^ "\n  " ^ p "2" "open_design  "
  ^ p "0" (value "open_design" j)
  ^ "\n  " ^ p "2" "reviewers  " ^ p "0" reviewers ^ "\n  " ^ p "2" "events  "
  ^ p "0" (string_of_int (List.length (rows (get "events" j))))
  ^ breaks_line ^ retracted_line ^ "\n"

let guard ~color j =
  let p = Terminal.paint color in
  let item row =
    "  "
    ^ p "32" (value "status" row)
    ^ "  "
    ^ p "0" (value "path" row)
    ^ "  "
    ^ p "2" (value "module" row ^ " · " ^ value "card" row ^ " · @" ^ value "holder" row)
  in
  let checked = List.map item (rows (get "checked" j)) in
  let body =
    if checked = [] then "  " ^ p "2" "No staged changes" else String.concat "\n" checked
  in
  p "32" ("✓ Guard passed · " ^ value "project" j ^ " / " ^ value "agent" j)
  ^ "\n  "
  ^ p "2" (value "authority" j ^ " · " ^ Terminal.short (value "board_commit" j))
  ^ "\n\n" ^ body ^ "\n\n  "
  ^ p "2" (value "notice" j)
  ^ "\n"
