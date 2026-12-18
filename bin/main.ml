type output = Auto | Json | Pretty
type options = { output : output; color : Terminal.color; operation : string option }

let defaults = { output = Auto; color = Terminal.Auto; operation = None }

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

let standard config command =
  match Botboard.Project_setup.run ~operation:config.operation command with
  | Some result -> result
  | None -> (
      match Board_page.run command with
      | Some result -> result
      | None -> (
          match Botboard.Guard.run command with
          | Some result -> result
          | None -> Botboard.Client.run ~operation:config.operation command))

let run args =
  let config, args = options defaults args in
  if args = [] then Coordinator.notify ();
  match Commands.help args with
  | Some help ->
      let color = Terminal.enabled config.color Unix.stdout in
      String.split_on_char '\n' help
      |> List.iter (fun line ->
          let heading = line <> "" && line.[0] <> ' ' in
          print_endline (Terminal.paint color (if heading then "1;34" else "0") line));
      0
  | None when args = [ "--version" ] ->
      print_endline ("bb " ^ Botboard.version);
      0
  | None -> (
      let command = Commands.normalize args in
      (match (command, config.operation) with
      | ("agent" :: "next" :: _ | "coordinator" :: _), Some _ ->
          Botboard.Fault.invalid "Local listeners do not accept --operation"
      | _ -> ());
      match Coordinator.run command with
      | Some result ->
          print_endline (Yojson.Basic.pretty_to_string result);
          0
      | None ->
          let result = standard config command in
          Coordinator.notify ();
          let pretty =
            match config.output with
            | Pretty -> true
            | Json -> false
            | Auto -> Unix.isatty Unix.stdout
          in
          if pretty then
            print_string
              (Display.render ~color:(Terminal.enabled config.color Unix.stdout) ~command result)
          else print_endline (Yojson.Basic.pretty_to_string result);
          0)

let () =
  let args = List.tl (Array.to_list Sys.argv) in
  let color_mode =
    try (fst (options defaults args)).color with Botboard.Fault.E _ -> Terminal.Auto
  in
  let error code text =
    let color = Terminal.enabled color_mode Unix.stderr in
    prerr_endline (Terminal.paint color "31;1" "bb: " ^ Terminal.safe text);
    code
  in
  let code =
    try run args with
    | Botboard.Fault.E fault ->
        let code, text = Botboard.Fault.explain fault in
        error code text
    | Sys_error s -> error 4 s
    | Unix.Unix_error (e, fn, arg) -> error 4 (fn ^ " " ^ arg ^ ": " ^ Unix.error_message e)
  in
  exit code
