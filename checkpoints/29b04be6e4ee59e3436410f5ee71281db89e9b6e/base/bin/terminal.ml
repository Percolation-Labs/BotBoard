type color = Auto | Always | Never

let enabled mode fd =
  let no_color = match Sys.getenv_opt "NO_COLOR" with Some s -> s <> "" | None -> false in
  (not no_color)
  &&
  match mode with
  | Never -> false
  | Always -> true
  | Auto -> Unix.isatty fd && Sys.getenv_opt "TERM" <> Some "dumb"

let safe text =
  let buf = Buffer.create (String.length text) in
  String.iter
    (fun c ->
      match c with
      | '\n' | '\r' | '\t' -> Buffer.add_char buf ' '
      | c when Char.code c < 32 || Char.code c = 127 ->
          Buffer.add_string buf (Printf.sprintf "\\x%02x" (Char.code c))
      | c -> Buffer.add_char buf c)
    text;
  Buffer.contents buf

let paint color code text =
  let text = safe text in
  if color then "\027[" ^ code ^ "m" ^ text ^ "\027[0m" else text

let short text = String.sub text 0 (min 10 (String.length text))

let width () =
  let columns =
    match Sys.getenv_opt "COLUMNS" with Some s -> int_of_string_opt s | None -> None
  in
  max 40 (min 110 (Option.value ~default:80 columns))

let rule count = String.concat "" (List.init (max 0 count) (fun _ -> "─"))

let wrap ~width text =
  let words = String.split_on_char ' ' (safe text) |> List.filter (fun s -> s <> "") in
  let rec lines current length accumulated = function
    | [] -> List.rev (if current = "" then accumulated else current :: accumulated)
    | word :: rest when current <> "" && length + 1 + String.length word > width ->
        lines word (String.length word) (current :: accumulated) rest
    | word :: rest ->
        let next = if current = "" then word else current ^ " " ^ word in
        lines next (String.length next) accumulated rest
  in
  lines "" 0 [] words
