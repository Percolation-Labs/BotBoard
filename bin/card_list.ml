open Yojson.Basic.Util

let value key row = match member key row with `String value -> value | _ -> ""

let entry color row =
  let card = member "card" row in
  let holder = member "holding" card in
  let identity =
    if holder = `Null then ""
    else "\n  " ^ value "agent" holder ^ " · attempt " ^ value "attempt" holder
  in
  let next =
    match member "next_command" row with
    | `List args ->
        "\n  " ^ String.concat " " (List.map (fun arg -> Filename.quote (to_string arg)) args)
    | _ -> ""
  in
  Terminal.paint color "1" (value "id" card)
  ^ "  " ^ value "status" card ^ "  " ^ value "title" card ^ identity
  ^ (match value "reason" card with "" -> "" | reason -> "\n  " ^ reason)
  ^ next

let render ~color result =
  let cards = member "cards" result |> to_list in
  Terminal.paint color "1;34" ("bb / cards · " ^ value "project" result)
  ^ "\n"
  ^ Terminal.paint color "2" (value "authority" result)
  ^ "\n\n"
  ^ (if cards = [] then "No matching cards."
     else String.concat "\n\n" (List.map (entry color) cards))
  ^ "\n"
