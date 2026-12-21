type view = {
  selected : string;
  layout : string;
  pending : string;
  query : string;
  results : string list;
}

type error = Stale | Invalid of string

let initial =
  { selected = ""; layout = "map"; pending = ""; query = ""; results = [] }

let matches query candidate =
  let s = String.lowercase_ascii candidate in
  let contains word =
    let n = String.length word in
    let rec loop i =
      i + n <= String.length s && (String.sub s i n = word || loop (i + 1))
    in
    loop 0
  in
  String.split_on_char ' ' (String.lowercase_ascii query)
  |> List.for_all contains

let scoped v action query layout =
  let invalid s = Error (Invalid s) in
  match action with
  | "expand" | "explain" -> Ok { v with pending = ""; layout = "detail" }
  | "run_here" -> Ok { v with pending = "" }
  | "suggestions" when query <> "" -> Ok { v with pending = query }
  | "suggest" when v.pending = "" -> Error Stale
  | "suggest" when List.mem layout [ "list"; "map"; "detail" ] && query <> "" ->
      Ok { v with layout; pending = "" }
  | _ -> invalid "Invalid action, question or layout"

let apply v ~current ~revision ~action ~target ~query ~layout ~known ~hits =
  if current <> revision then Error Stale
  else
    match action with
    | "context" when target = "" -> Ok initial
    | "context" | "show" ->
        if known then Ok { initial with selected = target }
        else Error (Invalid "Choose a known item")
    | "search" when query <> "" ->
        Ok { v with query; results = hits; pending = ""; layout = "list" }
    | _ when v.selected = "" || target = "" ->
        Error (Invalid "Select an item first")
    | _ when target <> v.selected || not known -> Error Stale
    | _ -> scoped v action query layout
