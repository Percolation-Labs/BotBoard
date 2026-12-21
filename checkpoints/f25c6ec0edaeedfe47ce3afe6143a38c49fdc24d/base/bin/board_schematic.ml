open Board_markup

let with_counts cards nodes =
  let counts = Hashtbl.create 32 in
  List.iter
    (fun c ->
      List.iter
        (fun name ->
          let id = string name in
          let total, active = Option.value ~default:(0, 0) (Hashtbl.find_opt counts id) in
          let active =
            active + if List.mem (value "status" c) [ "doing"; "waiting" ] then 1 else 0
          in
          Hashtbl.replace counts id (total + 1, active))
        (rows "modules" c))
    cards;
  List.map
    (fun node ->
      let total, active =
        Option.value ~default:(0, 0) (Hashtbl.find_opt counts (value "id" node))
      in
      match node with
      | `Assoc fields -> `Assoc (("cards", `Int total) :: ("active", `Int active) :: fields)
      | _ -> node)
    nodes

let render project cards =
  let nodes = rows "surface_map" project in
  if nodes = [] then
    "<div class=surface-missing><h4>Declare the system, then coordinate its surfaces.</h4><p>"
    ^ e "surface_error" project
    ^ "</p><p>The registered file map below remains authoritative for scope. Dependencies are not \
       inferred from file names.</p></div>"
  else
    let nodes = with_counts cards nodes in
    "<section class=schematic><div class=section-heading><div><span class=eyebrow>System \
     architecture</span><h4>Interfaces connect the work.</h4></div><span class=legend>Consumer → \
     provider · declared, not inferred</span></div><div class=graph-toolbar><label>Focus module \
     <select data-graph-focus><option value=''>Overview</option></select></label><span \
     data-graph-count></span></div><div class=graph-layout><div class=graph-canvas></div><aside \
     class=graph-inspector aria-live=polite><h4>Select a module</h4><p>Inspect its interfaces, \
     consumers and check obligations.</p></aside></div><script type=application/json data-graph>"
    ^ Board_paging.json (`List nodes)
    ^ "</script><noscript><p>Enable JavaScript for the interactive DAG; ownership and card details \
       remain below.</p></noscript><p class=graph-provenance>Declaration: surfaces.json in bundle \
       <code>" ^ e "bundle" project
    ^ "</code>. Current project declaration; active attempts retain their own bundle \
       pins.</p></section>"
