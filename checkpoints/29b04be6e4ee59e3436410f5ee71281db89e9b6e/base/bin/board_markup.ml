let get name = function
  | `Assoc fields -> Option.value ~default:`Null (List.assoc_opt name fields)
  | _ -> `Null

let string = function `String s -> s | `Int n -> string_of_int n | _ -> ""
let value k j = string (get k j)
let list = function `List xs -> xs | _ -> []
let rows k j = list (get k j)

let escape text =
  let b = Buffer.create (String.length text) in
  String.iter
    (function
      | '&' -> Buffer.add_string b "&amp;"
      | '<' -> Buffer.add_string b "&lt;"
      | '>' -> Buffer.add_string b "&gt;"
      | '"' -> Buffer.add_string b "&quot;"
      | '\'' -> Buffer.add_string b "&#39;"
      | c -> Buffer.add_char b c)
    text;
  Buffer.contents b

let e k j = escape (value k j)
let tag text = "<span class=tag>" ^ escape text ^ "</span>"

let table headers rows =
  if rows = [] then "<p class=empty>No records yet.</p>"
  else
    "<div class=table tabindex=0 role=region aria-label=\"Scrollable data \
     table\"><table><thead><tr>"
    ^ String.concat "" (List.map (fun h -> "<th>" ^ escape h ^ "</th>") headers)
    ^ "</tr></thead><tbody>"
    ^ String.concat ""
        (List.map
           (fun cells ->
             "<tr>" ^ String.concat "" (List.map (fun c -> "<td>" ^ c ^ "</td>") cells) ^ "</tr>")
           rows)
    ^ "</tbody></table></div>"

let code text = "<code>" ^ escape text ^ "</code>"
