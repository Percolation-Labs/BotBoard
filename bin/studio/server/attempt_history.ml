open Yojson.Safe.Util

let text key row = match member key row with `String s -> s | _ -> ""

let description holding =
  let model = text "model" holding in
  "Attempt " ^ text "attempt" holding ^ " · " ^ text "agent" holding
  ^ " · Model (self-reported): " ^ (if model = "" then "undeclared" else model)

let for_project project state =
  let seen = Hashtbl.create 32 and cards = Hashtbl.create 32 in
  let add receipt =
    let result = member "result" (member "result" receipt) in
    let holding = member "holding" result in
    if text "project" result = project && holding <> `Null then (
      let attempt = text "attempt" holding and card = text "id" result in
      if not (Hashtbl.mem seen attempt) then (
        Hashtbl.add seen attempt ();
        let prior = Option.value ~default:[] (Hashtbl.find_opt cards card) in
        Hashtbl.replace cards card (description holding :: prior)))
  in
  member "receipts" state |> to_list |> List.iter add;
  fun card -> Option.value ~default:[] (Hashtbl.find_opt cards card)
