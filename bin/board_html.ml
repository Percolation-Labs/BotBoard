open Board_markup

let card j =
  let holding = get "holding" j in
  let owner = if holding = `Null then "unheld" else "@" ^ value "agent" holding in
  let modules = String.concat ", " (List.map string (rows "modules" j)) in
  let checkpoint = get "checkpoint" j <> `Null in
  let details =
    (if holding = `Null then "" else "<p>Attempt <code>" ^ e "attempt" holding ^ "</code></p>")
    ^ (if checkpoint then "<p>Checkpoint <code>" ^ e "checkpoint" j ^ "</code></p>" else "")
    ^ if value "reason" j = "" then "" else "<p>" ^ e "reason" j ^ "</p>"
  in
  "<article class=card><div class=id>" ^ e "id" j ^ "</div><h4>" ^ e "title" j ^ "</h4><p>"
  ^ e "acceptance" j ^ "</p>" ^ "<div class=tags>" ^ tag owner ^ tag modules
  ^ (if checkpoint then tag "checkpoint retained" else "")
  ^ "</div>"
  ^ (if details = "" then ""
     else "<details><summary>Work details</summary>" ^ details ^ "</details>")
  ^ "</article>"

let column cards (state, label) =
  let selected = List.filter (fun c -> value "status" c = state) cards in
  "<section class=\"column " ^ state ^ "\"><h3>" ^ label ^ "<span class=count>"
  ^ string_of_int (List.length selected)
  ^ "</span></h3>"
  ^ (if selected = [] then "<p class=empty>No cards here.</p>"
     else String.concat "" (List.map card selected))
  ^ "</section>"

let evidence rows =
  let row j =
    let outcome = value "outcome" j in
    let style = if List.mem outcome [ "passed"; "failed"; "skipped" ] then outcome else "" in
    "<tr><td>" ^ e "card" j ^ "</td><td>" ^ e "check" j ^ "</td><td><code>" ^ e "commit" j
    ^ "</code></td><td class=\"" ^ style ^ "\">" ^ escape outcome ^ "</td></tr>"
  in
  if rows = [] then "<p class=empty>No reported checks.</p>"
  else
    "<div class=table tabindex=0 role=region aria-label=\"Scrollable check \
     results\"><table><thead><tr><th>Card</th><th>Check</th><th>Commit</th><th>Result</th></tr></thead><tbody>"
    ^ String.concat "" (List.map row rows)
    ^ "</tbody></table></div>"

let messages rows =
  let row j =
    "<li><strong>" ^ e "actor" j ^ " → " ^ e "target" j ^ "</strong><p>" ^ e "text" j
    ^ "</p><span class=id>" ^ e "id" j ^ "</span></li>"
  in
  if rows = [] then "<p class=empty>No messages yet.</p>"
  else "<ul>" ^ String.concat "" (List.map row (List.rev rows)) ^ "</ul>"

let tab_navigation prefix sections =
  List.map
    (fun (key, label, _) ->
      "<button type=button role=tab data-view=\"" ^ key ^ "\" id=\"" ^ prefix ^ "-tab-" ^ key
      ^ "\" aria-controls=\"" ^ prefix ^ "-" ^ key ^ "\" aria-selected=false tabindex=-1>" ^ label
      ^ "</button>")
    sections
  |> String.concat ""

let tab_panels prefix sections =
  List.map
    (fun (key, label, body) ->
      "<section class=panel role=tabpanel tabindex=0 id=\"" ^ prefix ^ "-" ^ key
      ^ "\" aria-labelledby=\"" ^ prefix ^ "-tab-" ^ key ^ "\"><h3>" ^ label ^ "</h3>" ^ body
      ^ "</section>")
    sections
  |> String.concat ""

let work_columns cards =
  "<div class=board>"
  ^ String.concat ""
      (List.map (column cards)
         [
           ("open", "Ready"); ("doing", "In progress"); ("waiting", "Waiting"); ("done", "Completed");
         ])
  ^ "</div>"

let project state j =
  let id = value "id" j in
  let owned k = List.filter (fun x -> value "project" x = id) (rows k state) in
  let cards = owned "cards" in
  let work = work_columns cards in
  let sections =
    [
      ("work", "Work", work);
      ("surfaces", "Surfaces", Board_views.surfaces j cards (owned "resources"));
      ("agents", "Agents", Board_views.agents (owned "agents") cards);
      ("protocol", "Working protocol", Board_views.protocol j cards);
      ( "checks",
        "Checks",
        evidence (owned "evidence")
        ^ "<p class=empty>Reported outcomes for exact commits; bb does not run the checks.</p>" );
      ("recovery", "Recovery", Board_views.recovery cards);
      ( "activity",
        "Activity",
        messages (owned "messages") ^ Board_activity.render id (rows "receipts" state) );
    ]
  in
  let prefix = "project-" ^ id in
  let tabs = tab_navigation prefix sections in
  let panels = tab_panels prefix sections in
  "<section class=project id=\"" ^ prefix ^ "\"><div class=project-head><h2>" ^ escape id
  ^ "</h2><span class=muted>"
  ^ string_of_int (List.length cards)
  ^ (if List.length cards = 1 then " card · " else " cards · ")
  ^ e "finish_policy" j ^ " completion</span></div><div role=tablist aria-label=\"" ^ escape id
  ^ " board views\">" ^ tabs ^ "</div>" ^ panels ^ "</section>"

let picker projects =
  if List.length projects < 2 then ""
  else
    "<div class=project-picker hidden><label for=project-picker>Project</label><select \
     id=project-picker>"
    ^ String.concat ""
        (List.map
           (fun p -> "<option value=\"project-" ^ e "id" p ^ "\">" ^ e "id" p ^ "</option>")
           projects)
    ^ "</select></div>"

let render ~generated_at snapshot =
  let state = get "state" snapshot in
  let projects = rows "projects" state in
  "<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport \
   content=\"width=device-width,initial-scale=1\">"
  ^ "<meta http-equiv=Content-Security-Policy content=\"default-src 'none'; style-src \
     'unsafe-inline'; script-src 'sha256-wA49TsG8nbwH1FdUskcbrcJT6TFnVFeS9VMpxSXhV8Y='; base-uri \
     'none'; form-action 'none'\">" ^ "<title>BotBoard · shared work</title><style>"
  ^ Board_assets.css
  ^ "</style><main><header><strong>bb / board</strong><span>Git-backed coordination</span></header>"
  ^ "<div class=notice>Read-only snapshot · " ^ escape generated_at
  ^ " · Refresh with <code>bb board open</code></div>"
  ^ (if projects = [] then "<p>No projects yet. Start with <code>bb project --help</code>.</p>"
     else picker projects ^ String.concat "" (List.map (project state) projects))
  ^ "<footer>Authority · " ^ e "authority" snapshot ^ "<br>Board commit · <code>"
  ^ e "board_commit" snapshot
  ^ "</code><br>Browser reload does not fetch Git. Generated locally; no server or external \
     assets.</footer></main><script>" ^ Board_assets.script ^ "</script></html>"
