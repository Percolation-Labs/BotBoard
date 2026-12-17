type color = Auto | Always | Never
let enabled mode fd =
  let no_color = match Sys.getenv_opt "NO_COLOR" with Some s -> s<>"" | None -> false in
  not no_color && match mode with
  | Never -> false
  | Always -> true
  | Auto -> Unix.isatty fd && Sys.getenv_opt "TERM" <> Some "dumb"
let safe text =
  let buf=Buffer.create (String.length text) in
  String.iter (fun c -> match c with
    | '\n' | '\r' | '\t' -> Buffer.add_char buf ' '
    | c when Char.code c < 32 || Char.code c = 127 ->
      Buffer.add_string buf (Printf.sprintf "\\x%02x" (Char.code c))
    | c -> Buffer.add_char buf c) text;
  Buffer.contents buf
let paint color code text =
  let text=safe text in if color then "\027["^code^"m"^text^"\027[0m" else text
let short text = String.sub text 0 (min 10 (String.length text))
