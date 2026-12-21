open Board_markup

let index records =
  let table = Hashtbl.create 32 in
  List.iter
    (fun row ->
      let key = value "card" row in
      Hashtbl.replace table key (row :: Option.value ~default:[] (Hashtbl.find_opt table key)))
    records;
  fun key -> List.rev (Option.value ~default:[] (Hashtbl.find_opt table key))

let words values = String.concat ", " (List.map escape values)
let strings key row = List.map string (rows key row)
let fact label text = "<div><dt>" ^ label ^ "</dt><dd>" ^ text ^ "</dd></div>"

let boundary nodes modules =
  let selected = List.filter (fun node -> List.mem (value "id" node) modules) nodes in
  let uses = List.concat_map (strings "uses") selected |> List.sort_uniq String.compare in
  let consumers =
    List.filter
      (fun node -> List.exists (fun id -> List.mem id modules) (strings "uses" node))
      nodes
    |> List.map (value "id")
  in
  let known =
    List.length selected = List.length modules
    && List.for_all (fun n -> get "declared" n = `Bool true) selected
  in
  let show xs = if xs = [] then "None declared" else words xs in
  let interfaces = List.concat_map (strings "interfaces") selected in
  "<dl class=card-facts>"
  ^ fact "Permitted" (words modules)
  ^ fact "Uses" (if known then show uses else "Not declared")
  ^ fact "Used by" (if nodes = [] then "Not declared" else show consumers)
  ^ "</dl><details class=contract-detail><summary>Interface contract</summary><dl>"
  ^ fact "Public files" (show interfaces)
  ^ fact "Check obligations" (show (List.concat_map (strings "checks") selected))
  ^ "</dl><ul>"
  ^ String.concat ""
      (List.concat_map
         (fun node ->
           List.map (fun clause -> "<li>" ^ escape clause ^ "</li>") (strings "clauses" node))
         selected)
  ^ "</ul><p>Current project declaration; attempt pins are shown below. A dependency grants no \
     write authority.</p></details>"

let evidence id records =
  Board_paging.table ~label:("Checks · " ^ id)
    [ "Check"; "Commit"; "Result"; "Attempt" ]
    (List.map
       (fun row ->
         ( Yojson.Basic.to_string row,
           [ e "check" row; code (value "commit" row); e "outcome" row; code (value "attempt" row) ]
         ))
       records)

let attempt_history project receipts =
  let seen = Hashtbl.create 32 in
  let records =
    List.filter_map
      (fun receipt ->
        let card = get "result" (get "result" receipt) in
        let holding = get "holding" card in
        let attempt = value "attempt" holding in
        if
          value "project" card <> project
          || holding = `Null || attempt = "" || Hashtbl.mem seen attempt
        then None
        else (
          Hashtbl.add seen attempt ();
          Some (`Assoc [ ("card", get "id" card); ("holding", holding) ])))
      receipts
  in
  index records

let attempts id records =
  Board_paging.table ~label:("Attempts · " ^ id)
    [ "Agent"; "Model (self-reported)"; "Attempt"; "Pinned bundle"; "Policy" ]
    (List.map
       (fun row ->
         let h = get "holding" row in
         ( Yojson.Basic.to_string row,
           [
             e "agent" h;
             (if value "model" h = "" then "Undeclared" else e "model" h);
             code (value "attempt" h);
             code (value "bundle" h);
             e "policy" h;
           ] ))
       records)

let details card resources checks history =
  let holding = get "holding" card in
  let pins =
    if holding = `Null then "<p>No current attempt. Historical evidence remains below.</p>"
    else
      "<dl>"
      ^ fact "Model (self-reported)"
          (if value "model" holding = "" then "Undeclared" else e "model" holding)
      ^ fact "Attempt" (code (value "attempt" holding))
      ^ fact "Pinned instructions" (code (value "bundle" holding))
      ^ fact "Pinned policy" (e "policy" holding)
      ^ "</dl>"
  in
  let body =
    "<h5>Acceptance</h5><p>" ^ e "acceptance" card ^ "</p><h5>Held surface</h5>"
    ^ (if resources = [] then "<p>No resources currently held.</p>"
       else
         Board_paging.list
           ~label:("Held · " ^ value "id" card)
           (List.map
              (fun r ->
                ( Yojson.Basic.to_string r,
                  "<p>" ^ e "kind" r ^ " · " ^ code (value "name" r) ^ "</p>" ))
              resources))
    ^ pins ^ "<h5>Recovery context</h5><p>" ^ e "reason" card ^ "</p>"
    ^ (if get "checkpoint" card = `Null then "<p>No retained checkpoint.</p>"
       else "<p>Checkpoint " ^ code (value "checkpoint" card) ^ "</p>")
    ^ "<h5>Recorded attempts</h5>"
    ^ attempts (value "id" card) history
    ^ "<h5>Recorded checks</h5>"
    ^ evidence (value "id" card) checks
    ^ "<p>Reported against exact commits; bb does not run or attest these checks.</p>"
  in
  "<details class=card-detail><summary>Inspect work &amp; evidence <span>"
  ^ string_of_int (List.length checks)
  ^ (if List.length checks = 1 then " check" else " checks")
  ^ "</span></summary>" ^ Board_paging.disclosure body ^ "</details>"

let renderer project resources checks receipts =
  let held = index resources and checked = index checks in
  let history = attempt_history (value "id" project) receipts in
  let nodes = rows "surface_map" project in
  fun card ->
    let id = value "id" card and holding = get "holding" card in
    let owner = if holding = `Null then "unheld" else "@" ^ value "agent" holding in
    "<article class=card><div class=card-meta><span class=id>" ^ escape id ^ "</span>" ^ tag owner
    ^ "</div><h4>" ^ e "title" card ^ "</h4><p class=acceptance>" ^ e "acceptance" card ^ "</p>"
    ^ boundary nodes (strings "modules" card)
    ^ details card (held id) (checked id) (history id)
    ^ "</article>"
