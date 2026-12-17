open Board_markup

let column render_card cards (state, label) =
  let selected = List.filter (fun c -> value "status" c = state) cards in
  "<section class=\"column " ^ state ^ "\"><h3>" ^ label ^ "<span class=count>"
  ^ string_of_int (List.length selected)
  ^ "</span></h3>"
  ^ (if selected = [] then "<p class=empty>No cards here.</p>"
     else
       Board_paging.list ~size:10 ~label
         (List.map (fun c -> (Yojson.Basic.to_string c, render_card c)) selected))
  ^ "</section>"

let evidence records =
  Board_paging.table ~label:"Checks"
    [ "Card"; "Check"; "Commit"; "Result" ]
    (List.map
       (fun j ->
         ( Yojson.Basic.to_string j,
           [ e "card" j; e "check" j; code (value "commit" j); e "outcome" j ] ))
       records)

let messages records =
  Board_paging.list ~label:"Messages"
    (List.map
       (fun j ->
         ( Yojson.Basic.to_string j,
           "<article><strong>" ^ e "actor" j ^ " → " ^ e "target" j ^ "</strong><p>" ^ e "text" j
           ^ "</p><span class=id>" ^ e "id" j ^ "</span></article>" ))
       (List.rev records))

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
      ^ "\" aria-labelledby=\"" ^ prefix ^ "-tab-" ^ key ^ "\"><h3>" ^ label ^ "</h3>"
      ^ Board_paging.panel body ^ "</section>")
    sections
  |> String.concat ""

let work_columns render_card cards =
  "<div class=board>"
  ^ String.concat ""
      (List.map (column render_card cards)
         [ ("open", "Ready"); ("doing", "In progress"); ("waiting", "Waiting") ])
  ^ "</div><details class=completed><summary>Completed · "
  ^ string_of_int (List.length (List.filter (fun c -> value "status" c = "done") cards))
  ^ "</summary>"
  ^ column render_card cards ("done", "Completed")
  ^ "</details>"

let project state j =
  let id = value "id" j in
  let owned k = List.filter (fun x -> value "project" x = id) (rows k state) in
  let cards = owned "cards" in
  let render_card =
    Board_cards.renderer j (owned "resources") (owned "evidence") (rows "receipts" state)
  in
  let work = work_columns render_card cards in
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
  ^ "policy: " ^ e "finish_policy" j ^ "</span></div><div role=tablist aria-label=\"" ^ escape id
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
     'unsafe-inline'; script-src 'sha256-RaQb36qE8vXO8w5kN0FEP+I7SGzCi/2wgu4CyvGSDi4='; base-uri \
     'none'; form-action 'none'\">" ^ "<title>BotBoard · shared work</title><style>"
  ^ Board_assets.css
  ^ "</style><main><header><strong>bb / board</strong><span>Git-backed coordination</span></header>"
  ^ "<div class=notice>Read-only snapshot · " ^ escape generated_at
  ^ " · Refresh with <code>bb board open</code></div>"
  ^ (if projects = [] then "<p>No projects yet. Start with <code>bb project --help</code>.</p>"
     else picker projects ^ String.concat "" (List.map (project state) projects))
  ^ "<p class=print-note>Print includes the selected project and current pages only. Search and \
     paginate in the HTML snapshot for further records.</p><footer>Authority · "
  ^ e "authority" snapshot ^ "<br>Board commit · <code>" ^ e "board_commit" snapshot
  ^ "</code><br>Browser reload does not fetch Git. Generated locally; no server or external \
     assets.</footer></main><script>" ^ Board_assets.script ^ "</script></html>"
