type output = Auto | Json | Pretty
type options = { output : output; color : Terminal.color; operation : string option; quiet : bool }

let defaults = { output = Auto; color = Terminal.Auto; operation = None; quiet = false }

let rec options config = function
  | "--json" :: rest -> options { config with output = Json } rest
  | "--pretty" :: rest -> options { config with output = Pretty } rest
  | "--operation" :: id :: rest ->
      Botboard.Domain.id id;
      options { config with operation = Some id } rest
  | "--color" :: mode :: rest ->
      let color =
        match mode with
        | "auto" -> Terminal.Auto
        | "always" -> Terminal.Always
        | "never" -> Terminal.Never
        | _ -> Botboard.Fault.invalid "Colour must be auto, always or never"
      in
      options { config with color } rest
  | ("--color" | "--operation") :: [] -> Botboard.Fault.invalid "Missing option value"
  | args -> (config, args)

let parse args =
  let config, args = options defaults args in
  let quiet = match args with "guard" :: tail -> List.mem "--quiet" tail | _ -> false in
  ({ config with quiet }, if quiet then List.filter (( <> ) "--quiet") args else args)

let help config text =
  let color = Terminal.enabled config.color Unix.stdout in
  String.split_on_char '\n' text
  |> List.iter (fun line ->
      let heading = line <> "" && line.[0] <> ' ' in
      print_endline (Terminal.paint color (if heading then "1;34" else "0") line))

let result config ~command value =
  let pretty =
    match config.output with Pretty -> true | Json -> false | Auto -> Unix.isatty Unix.stdout
  in
  if config.quiet then ()
  else if pretty then
    print_string (Display.render ~color:(Terminal.enabled config.color Unix.stdout) ~command value)
  else print_endline (Yojson.Basic.pretty_to_string value)

let protect args run =
  let config = try fst (parse args) with Botboard.Fault.E _ -> defaults in
  let error code text =
    let color = Terminal.enabled config.color Unix.stderr in
    if not config.quiet then
      String.split_on_char '\n' text
      |> List.iter (fun line ->
          prerr_endline (Terminal.paint color "31;1" "bb: " ^ Terminal.safe line));
    code
  in
  try run () with
  | Botboard.Fault.E fault ->
      let code, text = Botboard.Fault.explain fault in
      error code text
  | Sys_error text -> error 4 text
  | Unix.Unix_error (e, fn, arg) -> error 4 (fn ^ " " ^ arg ^ ": " ^ Unix.error_message e)
