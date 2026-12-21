let json value =
  let source = Yojson.Basic.to_string value in
  let buffer = Buffer.create (String.length source) in
  String.iter
    (function '<' -> Buffer.add_string buffer "\\u003c" | c -> Buffer.add_char buffer c)
    source;
  Buffer.contents buffer

let rec first n = function _ when n = 0 -> [] | [] -> [] | x :: rest -> x :: first (n - 1) rest

let render ?(size = 25) ~label ~opening ~closing records =
  let escape = Board_markup.escape in
  let count = List.length records in
  let data = `List (List.map (fun (text, html) -> `List [ `String text; `String html ]) records) in
  "<div class=paged data-label=\"" ^ escape label ^ "\" data-size=\"" ^ string_of_int size
  ^ "\"><div class=paging-controls hidden><label>Search " ^ escape label
  ^ " <input type=search></label><label>Per page \
     <select><option>10</option><option>25</option><option>50</option>"
  ^ "<option>100</option></select></label><span class=page-range aria-live=polite></span>"
  ^ "<div class=page-buttons><button type=button data-go=first>First</button>"
  ^ "<button type=button data-go=previous>Previous</button>"
  ^ "<button type=button data-go=next>Next</button><button type=button data-go=last>Last</button>"
  ^ "</div></div><div class=page-content>" ^ opening
  ^ String.concat "" (List.map snd (first size records))
  ^ closing ^ "</div><p class=page-empty hidden>No matching records.</p>"
  ^ "<span class=page-fallback>First "
  ^ string_of_int (min size count)
  ^ " of " ^ string_of_int count
  ^ " · enable JavaScript to search and page through all records.</span>"
  ^ "<script type=application/json data-records>" ^ json data ^ "</script></div>"

let fallback body =
  let buffer = Buffer.create 4096 in
  let length = String.length body in
  let starts offset text =
    offset + String.length text <= length && String.sub body offset (String.length text) = text
  in
  let rec copy offset =
    if offset < length then
      if starts offset "<script type=application/json data-records>" then
        skip "</script>" (offset + String.length "<script type=application/json data-records>")
      else if starts offset "<template data-detail>" then
        skip "</template>" (offset + String.length "<template data-detail>")
      else if starts offset "<noscript>" then copy (offset + String.length "<noscript>")
      else if starts offset "</noscript>" then copy (offset + String.length "</noscript>")
      else (
        Buffer.add_char buffer body.[offset];
        copy (offset + 1))
  and skip closing offset =
    if offset < length then
      if starts offset closing then copy (offset + String.length closing)
      else skip closing (offset + 1)
  in
  copy 0;
  Buffer.contents buffer

let panel body =
  "<template data-panel>" ^ body ^ "</template><div class=panel-content></div><noscript>"
  ^ fallback body ^ "</noscript>"

let table ~label headers records =
  let open Board_markup in
  if records = [] then "<p class=empty>No records yet.</p>"
  else
    let opening =
      "<div class=table tabindex=0 role=region aria-label=\"" ^ escape label
      ^ "\"><table><thead><tr>"
      ^ String.concat "" (List.map (fun h -> "<th>" ^ escape h ^ "</th>") headers)
      ^ "</tr></thead><tbody data-items>"
    in
    render ~label ~opening ~closing:"</tbody></table></div>"
      (List.map
         (fun (text, cells) ->
           ( text,
             "<tr>" ^ String.concat "" (List.map (fun c -> "<td>" ^ c ^ "</td>") cells) ^ "</tr>" ))
         records)

let list ?(size = 25) ~label records =
  render ~size ~label ~opening:"<div data-items>" ~closing:"</div>" records

let disclosure body =
  "<template data-detail>" ^ body ^ "</template><div data-detail-content></div><noscript>"
  ^ fallback body ^ "</noscript>"
