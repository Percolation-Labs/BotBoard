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

let utf8_suffix_start s start =
  let len = String.length s in
  let rec loop i =
    if i >= len then len
    else if Char.code s.[i] land 0xc0 <> 0x80 then i
    else loop (i + 1)
  in
  loop start

let append_bounded buf limit chunk =
  let len = String.length chunk in
  if len = 0 then ()
  else if len >= limit then (
    let start = utf8_suffix_start chunk (len - limit) in
    Buffer.clear buf;
    Buffer.add_string buf (String.sub chunk start (len - start)))
  else
    let total = Buffer.length buf + len in
    if total <= limit then Buffer.add_string buf chunk
    else
      let keep = limit - len in
      let existing = Buffer.contents buf in
      let start = utf8_suffix_start existing (String.length existing - keep) in
      Buffer.clear buf;
      Buffer.add_string buf
        (String.sub existing start (String.length existing - start));
      Buffer.add_string buf chunk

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
      let pos = utf8_suffix_start clean (String.length clean - limit) in
      "…" ^ String.sub clean pos (String.length clean - pos)

let combine_output out err =
  let parts = List.filter (fun s -> String.trim s <> "") [ out; err ] in
  sanitize_output (String.concat "\n" parts)

let emit_safe callback text = try callback text with _ -> ()

let maybe_emit ~force on_output out_buf err_buf last_emit dirty last_sent =
  match on_output with
  | None -> ()
  | Some callback ->
      if !dirty then
        let now = Unix.gettimeofday () in
        if force || now -. !last_emit >= 0.2 then (
          dirty := false;
          let combined =
            combine_output (Buffer.contents out_buf) (Buffer.contents err_buf)
          in
          if combined <> "" && combined <> !last_sent then (
            last_emit := now;
            last_sent := combined;
            emit_safe callback combined))

let resolve_prog cwd prog =
  if Filename.is_relative prog && String.contains prog '/' then
    Filename.concat cwd prog
  else prog

let exec_capture ?on_output ?cwd ~timeout tool args =
  let started = Unix.gettimeofday () in
  let elapsed () =
    max 0 (int_of_float ((Unix.gettimeofday () -. started) *. 1000.))
  in
  let cmd = (tool, Array.of_list (tool :: args)) in
  Lwt.catch
    (fun () ->
      Lwt_process.with_process_full ?cwd ~timeout cmd (fun p ->
          let* () = Lwt_io.close p#stdin in
          let out_buf = Buffer.create 512 in
          let err_buf = Buffer.create 512 in
          let last_emit = ref 0.0 in
          let dirty = ref false in
          let last_sent = ref "" in
          let read_stream ch buf =
            let rec loop () =
              let* chunk = Lwt_io.read ~count:4096 ch in
              if chunk = "" then (
                maybe_emit ~force:true on_output out_buf err_buf last_emit dirty
                  last_sent;
                Lwt.return_unit)
              else (
                append_bounded buf 8192 chunk;
                dirty := true;
                maybe_emit ~force:false on_output out_buf err_buf last_emit
                  dirty last_sent;
                loop ())
            in
            loop ()
          in
          let* (), () =
            Lwt.both (read_stream p#stdout out_buf)
              (read_stream p#stderr err_buf)
          in
          maybe_emit ~force:true on_output out_buf err_buf last_emit dirty
            last_sent;
          let+ status = p#status in
          let output =
            combine_output (Buffer.contents out_buf) (Buffer.contents err_buf)
          in
          (status, output, elapsed ())))
    (function
      | Lwt_unix.Timeout ->
          Lwt.return (Unix.WSIGNALED Sys.sigterm, "Timed out.", elapsed ())
      | Unix.Unix_error ((Unix.ENOENT | Unix.EACCES), _, _) ->
          Lwt.return (Unix.WEXITED 127, "", elapsed ())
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

let execute_in ?on_output base_cwd target =
  match target with
  | Dune exe ->
      let source = Filename.chop_extension exe ^ ".ml" in
      if not (Sys.file_exists (Filename.concat base_cwd source)) then
        Lwt.fail_with "Missing check"
      else
        exec_capture ?on_output ~cwd:base_cwd ~timeout:60. "dune"
          [ "exec"; "--root"; "."; exe ]
  | Node script ->
      let modules = Filename.concat (Sys.getcwd ()) "node_modules" in
      if not (Sys.file_exists (Filename.concat base_cwd script)) then
        Lwt.fail_with "Missing check"
      else if not (Sys.is_directory modules) then
        Lwt.fail_with "Install dependencies"
      else (
        Unix.symlink modules (Filename.concat base_cwd "node_modules");
        exec_capture ?on_output ~cwd:base_cwd ~timeout:60. "node" [ script ])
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
            exec_capture ?on_output ~cwd:exec_cwd ~timeout tool args)

let run_archive ?on_output commit target =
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
      execute_in ?on_output cwd target)
    (fun () ->
      Studio_safe.Fs.remove_tree temp;
      Lwt.return_unit)

let run ?on_output commit target =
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
          let* status, output, duration_ms =
            execute_in ?on_output (Sys.getcwd ()) target
          in
          let* head = Board.head () in
          let* after = dirty_worktree () in
          match (head = commit, after) with
          | true, Ok [] -> Lwt.return (Ok (status, output, duration_ms))
          | _ -> Lwt.return (Error "Source changed while the check ran.")))
  | _ ->
      let+ res = run_archive ?on_output commit target in
      Ok res
