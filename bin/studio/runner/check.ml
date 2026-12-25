open Lwt.Syntax

type mode = Archive | Worktree

type target =
  | Dune of string
  | Node of string
  | Command of {
      argv : string list;
      cwd : string;
      timeout : float;
      mode : mode;
    }

let resolve = function
  | "studio" -> Some (Dune "test/focus_test.exe")
  | "domain" -> Some (Dune "runner/test_runner.exe")
  | "canvas" -> Some (Node "web/test.mjs")
  | "voice" -> Some (Node "voice/test.mjs")
  | _ -> None

let exec ?cwd ?(timeout = 60.) tool args =
  Lwt_process.exec ?cwd ~timeout ~stdin:`Dev_null ~stderr:`Dev_null
    ~stdout:`Dev_null
    (tool, Array.of_list (tool :: args))

let require tool args =
  let* status = exec tool args in
  match status with
  | Unix.WEXITED 0 -> Lwt.return_unit
  | _ -> Lwt.fail_with "Cannot prepare archive"

let read_capped ch limit =
  let buf = Buffer.create 512 in
  let rec loop () =
    let* chunk = Lwt_io.read ~count:4096 ch in
    if chunk = "" then Lwt.return (Buffer.contents buf)
    else (
      let rem = limit - Buffer.length buf in
      if rem > 0 then
        Buffer.add_string buf (String.sub chunk 0 (min rem (String.length chunk)));
      loop ())
  in
  loop ()

let sanitize_output text =
  let trimmed = String.trim text in
  if trimmed = "" then ""
  else
    let clean =
      if String.is_valid_utf_8 trimmed then trimmed
      else Studio_safe.Board_events.utf8_prefix (String.length trimmed) trimmed
    in
    let limit = 1200 in
    if String.length clean <= limit then clean
    else
      let start = String.length clean - limit in
      let rec valid_start i =
        if i >= String.length clean then String.length clean
        else if Char.code clean.[i] land 0xc0 <> 0x80 then i
        else valid_start (i + 1)
      in
      let pos = valid_start start in
      "…" ^ String.sub clean pos (String.length clean - pos)

let combine_output out err =
  let parts = List.filter (fun s -> String.trim s <> "") [ out; err ] in
  sanitize_output (String.concat "\n" parts)

let resolve_prog cwd prog =
  if Filename.is_relative prog && String.contains prog '/' then
    Filename.concat cwd prog
  else prog

let exec_capture ?cwd ~timeout tool args =
  let cmd = (tool, Array.of_list (tool :: args)) in
  Lwt.catch
    (fun () ->
      Lwt_process.with_process_full ?cwd ~timeout cmd
        (fun p ->
          let* () = Lwt_io.close p#stdin in
          let* out, err =
            Lwt.both (read_capped p#stdout 8192) (read_capped p#stderr 8192)
          in
          let+ status = p#status in
          (status, combine_output out err)))
    (function
      | Lwt_unix.Timeout ->
          Lwt.return (Unix.WSIGNALED Sys.sigterm, "Timed out.")
      | Unix.Unix_error ((Unix.ENOENT | Unix.EACCES), _, _) ->
          Lwt.return (Unix.WEXITED 127, "")
      | exn -> Lwt.fail exn)

let dirty_worktree () =
  let+ res =
    Studio_safe.Git.run ~timeout:10.
      [ "status"; "--porcelain=v1"; "-z"; "--untracked-files=normal" ]
  in
  match res with
  | Error _ -> Error "Cannot inspect working tree status."
  | Ok "" -> Ok []
  | Ok raw ->
      let ignored = function
        | ".studio-token" | ".studio-log" -> true
        | _ -> false
      in
      let rec parse acc = function
        | [] -> List.rev acc
        | "" :: rest -> parse acc rest
        | entry :: rest when String.length entry >= 4 ->
            let path = String.sub entry 3 (String.length entry - 3) in
            let rest =
              if entry.[0] = 'R' || entry.[0] = 'C' then
                match rest with _ :: tail -> tail | [] -> []
              else rest
            in
            let acc =
              if String.starts_with ~prefix:"?? " entry && ignored path then acc
              else path :: acc
            in
            parse acc rest
        | _ :: rest -> parse acc rest
      in
      Ok (parse [] (String.split_on_char '\000' raw))

let execute_in base_cwd target =
  match target with
  | Dune exe ->
      let source = Filename.chop_extension exe ^ ".ml" in
      if not (Sys.file_exists (Filename.concat base_cwd source)) then
        Lwt.fail_with "Missing check"
      else exec_capture ~cwd:base_cwd ~timeout:60. "dune" [ "exec"; "--root"; "."; exe ]
  | Node script ->
      let modules = Filename.concat (Sys.getcwd ()) "node_modules" in
      if not (Sys.file_exists (Filename.concat base_cwd script)) then
        Lwt.fail_with "Missing check"
      else if not (Sys.is_directory modules) then
        Lwt.fail_with "Install dependencies"
      else (
        Unix.symlink modules (Filename.concat base_cwd "node_modules");
        exec_capture ~cwd:base_cwd ~timeout:60. "node" [ script ])
  | Command { argv; cwd; timeout; _ } -> (
      match argv with
      | [] -> Lwt.fail_with "Empty check command"
      | prog :: args ->
          let exec_cwd =
            if cwd = "" || cwd = "." then base_cwd
            else Filename.concat base_cwd cwd
          in
          if not (Sys.file_exists exec_cwd && Sys.is_directory exec_cwd) then
            Lwt.fail_with ("Missing check directory " ^ cwd)
          else
            let tool = resolve_prog exec_cwd prog in
            exec_capture ~cwd:exec_cwd ~timeout tool args)

let run_archive commit target =
  let temp = Filename.temp_dir "studio-" "" in
  let archive = Filename.concat temp "source.tar" in
  let cwd = Filename.concat temp "source" in
  Lwt.finalize
    (fun () ->
      Unix.mkdir cwd 0o700;
      let* () =
        require "git" [ "archive"; "--format=tar"; "-o"; archive; commit ]
      in
      let* () = require "tar" [ "-xf"; archive; "-C"; cwd ] in
      execute_in cwd target)
    (fun () ->
      Studio_safe.Fs.remove_tree temp;
      Lwt.return_unit)

let run commit target =
  match target with
  | Command { mode = Worktree; _ } -> (
      let* before = dirty_worktree () in
      match before with
      | Error reason -> Lwt.return (Error reason)
      | Ok (_ :: _) ->
          Lwt.return
            (Error
               "Working tree has uncommitted changes. Commit before running \
                worktree check.")
      | Ok [] -> (
          let* status, output = execute_in (Sys.getcwd ()) target in
          let* head = Board.head () in
          let* after = dirty_worktree () in
          match (head = commit, after) with
          | true, Ok [] -> Lwt.return (Ok (status, output))
          | _ -> Lwt.return (Error "Source changed while the check ran.")))
  | _ ->
      let+ res = run_archive commit target in
      Ok res
