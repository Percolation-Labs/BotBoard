open Board_markup
let css = {|
:root{--paper:#f8f6ef;--ink:#172b3c;--blue:#254dce;--muted:#687580;--line:#d9dfde;--green:#226443;--amber:#945c0b}
*{box-sizing:border-box}body{margin:0;background:var(--paper);color:var(--ink);font:15px/1.55 system-ui,sans-serif}
main{max-width:1360px;margin:auto;padding:32px 38px 60px}header{display:flex;justify-content:space-between;border-bottom:1px solid var(--line);padding-bottom:18px;font-size:12px}
a{color:var(--blue)}h1{font:58px/1.08 Georgia,serif;letter-spacing:-2px;margin:38px 0 18px}h1 em{color:var(--blue);font-weight:400}
.intro{font:21px/1.5 Georgia,serif;max-width:760px}.muted{color:var(--muted)}.notice{padding:15px 20px;background:#e9edf7;font-size:12px;margin:25px 0}
nav{display:flex;gap:16px;flex-wrap:wrap;margin:22px 0}nav a{text-decoration:none;border-bottom:1px solid var(--blue)}
.project{margin-top:44px}.project-head{display:flex;justify-content:space-between;align-items:baseline;gap:20px}.project-head h2{font:34px Georgia,serif;margin:0}
.summary{display:flex;gap:22px;flex-wrap:wrap;color:var(--muted);font-size:12px;margin:16px 0 22px}.summary b{font-size:19px;color:var(--ink)}
.board{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px}.column{padding:15px;background:#eeeee8;border-top:3px solid #97a3ac}
.column.doing{border-color:var(--blue)}.column.waiting{border-color:var(--amber)}.column.done{border-color:var(--green)}.column h3{font-size:12px;margin:0 0 16px}.count{float:right;color:var(--muted)}
.card{background:#fffefb;border:1px solid var(--line);padding:18px;margin-bottom:12px;overflow-wrap:anywhere}.card h4{font:22px/1.25 Georgia,serif;margin:9px 0 13px}.id{font:10px ui-monospace,monospace;color:var(--blue)}
.card p{font-size:12px;color:var(--muted);white-space:pre-wrap}.tags{display:flex;flex-wrap:wrap;gap:5px}.tag{border:1px solid var(--line);padding:3px 6px;font-size:10px}
details{font-size:11px;margin-top:13px;color:var(--muted)}summary{cursor:pointer}code{font:11px ui-monospace,monospace;overflow-wrap:anywhere}.empty{color:var(--muted);font-size:12px}
.two{display:grid;grid-template-columns:1fr 1fr;gap:30px;margin-top:26px}.box{border-top:1px solid var(--line);padding-top:18px;min-width:0}.box h3{font-size:14px;margin:0 0 12px}
ul{padding:0;list-style:none}li{border-bottom:1px solid var(--line);padding:12px 0;font-size:13px;overflow-wrap:anywhere}li p{margin:6px 0;white-space:pre-wrap}li strong{font-size:12px;color:var(--blue)}
.table{overflow:auto}table{border-collapse:collapse;width:100%;font-size:12px}td,th{border-bottom:1px solid var(--line);padding:10px 7px;text-align:left;overflow-wrap:anywhere}.passed{color:var(--green)}.failed{color:#a12e2e}.skipped{color:var(--muted)}
footer{border-top:1px solid var(--line);padding-top:20px;margin-top:40px;font-size:11px;color:var(--muted);overflow-wrap:anywhere}
@media(max-width:1000px){.board{grid-template-columns:repeat(2,minmax(0,1fr))}}@media(max-width:600px){main{padding:24px 18px}.board,.two{grid-template-columns:1fr}h1{font-size:42px}.project-head{display:block}header{gap:15px}}
@media print{body{background:white}main{padding:0}.card{break-inside:avoid}nav{display:none}.board{grid-template-columns:repeat(2,1fr)}}
|}
let card j =
 let holding=get "holding" j in
 let owner=if holding=`Null then "unheld" else "@"^value "agent" holding in
 let modules=String.concat ", " (List.map string (rows "modules" j)) in
 let checkpoint=get "checkpoint" j<>`Null in
 let details=(if holding=`Null then "" else "<p>Attempt <code>"^e "attempt" holding^"</code></p>")^
   (if checkpoint then "<p>Checkpoint <code>"^e "checkpoint" j^"</code></p>" else "")^
   (if value "reason" j="" then "" else "<p>"^e "reason" j^"</p>") in
 "<article class=card><div class=id>"^e "id" j^"</div><h4>"^e "title" j^"</h4><p>"^e "acceptance" j^"</p>"^
 "<div class=tags>"^tag owner^tag modules^(if checkpoint then tag "checkpoint retained" else "")^"</div>"^
 (if details="" then "" else "<details><summary>Work details</summary>"^details^"</details>")^"</article>"
let column cards (state,label) =
 let selected=List.filter (fun c->value "status" c=state) cards in
 "<section class=\"column "^state^"\"><h3>"^label^"<span class=count>"^string_of_int (List.length selected)^"</span></h3>"^
 (if selected=[] then "<p class=empty>No cards here.</p>" else String.concat "" (List.map card selected))^"</section>"
let evidence rows =
 let row j =
  let outcome=value "outcome" j in
  let style=if List.mem outcome ["passed";"failed";"skipped"] then outcome else "" in
  "<tr><td>"^e "card" j^"</td><td>"^e "check" j^"</td><td><code>"^e "commit" j^"</code></td><td class=\""^style^"\">"^escape outcome^"</td></tr>" in
 if rows=[] then "<p class=empty>No reported checks.</p>" else
 "<div class=table tabindex=0 role=region aria-label=\"Scrollable check results\"><table><thead><tr><th>Card</th><th>Check</th><th>Commit</th><th>Result</th></tr></thead><tbody>"^String.concat "" (List.map row rows)^"</tbody></table></div>"
let messages rows =
 let row j="<li><strong>"^e "actor" j^" → "^e "target" j^"</strong><p>"^e "text" j^"</p><span class=id>"^e "id" j^"</span></li>" in
 if rows=[] then "<p class=empty>No messages yet.</p>" else "<ul>"^String.concat "" (List.map row (List.rev rows))^"</ul>"
let project state j =
 let id=value "id" j in
 let owned k=List.filter (fun x->value "project" x=id) (rows k state) in
 let cards=owned "cards" in
 let work="<div class=board>"^String.concat "" (List.map (column cards) ["open","Ready";"doing","In progress";"waiting","Waiting";"done","Completed"])^"</div>" in
 let sections=["work","Work",work; "surfaces","Surfaces",Board_views.surfaces j cards (owned "resources");
  "agents","Agents",Board_views.agents (owned "agents") cards;
  "protocol","Working protocol",Board_views.protocol j cards;
  "checks","Checks",evidence (owned "evidence")^"<p class=empty>Reported outcomes for exact commits; bb does not run the checks.</p>";
  "recovery","Recovery",Board_views.recovery cards;
  "activity","Activity",messages (owned "messages")^Board_activity.render id (rows "receipts" state)] in
 let prefix="project-"^id in
 let tabs=List.map (fun (key,label,_)->"<button type=button role=tab data-view=\""^key^"\" id=\""^prefix^"-tab-"^key^
  "\" aria-controls=\""^prefix^"-"^key^"\" aria-selected=false tabindex=-1>"^label^"</button>") sections |> String.concat "" in
 let panels=List.map (fun (key,label,body)->"<section class=panel role=tabpanel tabindex=0 id=\""^prefix^"-"^key^
  "\" aria-labelledby=\""^prefix^"-tab-"^key^"\"><h3>"^label^"</h3>"^body^"</section>") sections |> String.concat "" in
 "<section class=project id=\""^prefix^"\"><div class=project-head><h2>"^escape id^"</h2><span class=muted>"^
 string_of_int (List.length cards)^(if List.length cards=1 then " card · " else " cards · ")^e "finish_policy" j^" completion</span></div><div role=tablist aria-label=\""^
 escape id^" board views\">"^tabs^"</div>"^panels^"</section>"
let picker projects =
 if List.length projects<2 then "" else
 "<div class=project-picker hidden><label for=project-picker>Project</label><select id=project-picker>"^
 String.concat "" (List.map (fun p->"<option value=\"project-"^e "id" p^"\">"^e "id" p^"</option>") projects)^"</select></div>"
let render ~generated_at snapshot =
 let state=get "state" snapshot in let projects=rows "projects" state in
 "<!doctype html><html lang=en><meta charset=utf-8><meta name=viewport content=\"width=device-width,initial-scale=1\">"^
 "<meta http-equiv=Content-Security-Policy content=\"default-src 'none'; style-src 'unsafe-inline'; script-src 'sha256-KcgaMdUVWS48WrZMzhz0WHxdxKKsZFWMLm019OMHx2A='; base-uri 'none'; form-action 'none'\">"^
 "<title>BotBoard · shared work</title><style>"^css^Board_tabs.css^"</style><main><header><strong>bb / board</strong><span>Git-backed coordination</span></header>"^
 "<div class=notice>Read-only snapshot · "^escape generated_at^" · Refresh with <code>bb board open</code></div>"^
 (if projects=[] then "<p>No projects yet. Start with <code>bb project --help</code>.</p>" else picker projects^String.concat "" (List.map (project state) projects))^
 "<footer>Authority · "^e "authority" snapshot^"<br>Board commit · <code>"^e "board_commit" snapshot^
 "</code><br>Browser reload does not fetch Git. Generated locally; no server or external assets.</footer></main><script>"^Board_tabs.script^"</script></html>"
