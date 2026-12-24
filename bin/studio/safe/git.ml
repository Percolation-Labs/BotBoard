open Lwt.Syntax

type batch_entry = Blob of string | Missing | Other

let bb_bin () = Option.value ~default:"bb" (Sys.getenv_opt "BB_BIN")

let capture ?(timeout = 30.) ?cwd ?(limit = 67_108_864) tool args =
  let command = (tool, Array.of_list (tool :: args)) in
  Lwt.catch
    (fun () ->
      Lwt_process.with_process_in ?cwd ~timeout ~stdin:`Dev_null ~stderr:`Dev_null command
        (fun proc ->
          let output = Buffer.create 4096 in
          let too_large = ref false in
          let rec read () =
            let* chunk = Lwt_io.read ~count:8192 proc#stdout in
            if chunk = "" then Lwt.return_unit
            else if Buffer.length output + String.length chunk > limit then (
              too_large := true;
              proc#terminate;
              Lwt.return_unit)
            else (
              Buffer.add_string output chunk;
              read ())
          in
          let* () = read () in
          let+ status = proc#status in
          if !too_large then Error "Output exceeded size limit"
          else
            match status with
            | Unix.WEXITED 0 -> Ok (Buffer.contents output)
            | _ -> Error (tool ^ " exited non-zero")))
    (fun ex -> Lwt.return (Error (Printexc.to_string ex)))

let run ?timeout ?cwd ?limit args =
  capture ?timeout ?cwd ?limit "git" ("-c" :: "core.quotepath=false" :: args)

let run_truncated ?(timeout = 60.) ?cwd ?(limit = 67_108_864) args =
  let full = "-c" :: "core.quotepath=false" :: args in
  let command = ("git", Array.of_list ("git" :: full)) in
  Lwt.catch
    (fun () ->
      Lwt_process.with_process_in ?cwd ~timeout ~stdin:`Dev_null ~stderr:`Dev_null command
        (fun proc ->
          let buf = Buffer.create 65536 in
          let truncated = ref false in
          let rec read () =
            let* chunk = Lwt_io.read ~count:16384 proc#stdout in
            if chunk = "" then Lwt.return_unit
            else if Buffer.length buf + String.length chunk > limit then (
              truncated := true;
              proc#terminate;
              Lwt.return_unit)
            else (
              Buffer.add_string buf chunk;
              read ())
          in
          let* () = read () in
          let+ status = proc#status in
          match status with
          | Unix.WEXITED 0 -> Ok (Buffer.contents buf, false)
          | _ when !truncated -> Ok (Buffer.contents buf, true)
          | _ -> Error "git exited non-zero"))
    (fun ex -> Lwt.return (Error (Printexc.to_string ex)))

let is_hex_oid oid =
  let hex = function '0' .. '9' | 'a' .. 'f' -> true | _ -> false in
  List.mem (String.length oid) [ 40; 64 ] && String.for_all hex oid

let resolve_commit ?(timeout = 15.) ?cwd revision =
  let rev = String.trim revision in
  if
    rev = "" || String.length rev > 256 || rev.[0] = '-'
    || String.exists (fun c -> Char.code c < 32 || Char.code c = 127) rev
  then Lwt.return (Error "Invalid Git revision")
  else
    let+ res =
      run ~timeout ?cwd [ "rev-parse"; "--verify"; "--end-of-options"; rev ^ "^{commit}" ]
    in
    match res with
    | Ok raw ->
        let oid = String.trim raw in
        if is_hex_oid oid then Ok oid else Error "Invalid Git revision"
    | Error _ -> Error "Git could not resolve revision"

let parse_batch raw count =
  let rec loop offset acc remaining =
    if remaining <= 0 || offset >= String.length raw then Ok (List.rev acc)
    else
      match String.index_from_opt raw offset '\n' with
      | None -> Error "Truncated git cat-file --batch stream"
      | Some eol -> (
          let header = String.sub raw offset (eol - offset) in
          match String.split_on_char ' ' header with
          | [ _; "blob"; bytes ] -> (
              match int_of_string_opt bytes with
              | Some size when size >= 0 && eol + 1 + size <= String.length raw ->
                  let body = String.sub raw (eol + 1) size in
                  loop (eol + size + 2) (Blob body :: acc) (remaining - 1)
              | _ -> Error "Malformed blob entry in git cat-file --batch")
          | [ _; ("tree" | "commit" | "tag"); bytes ] -> (
              match int_of_string_opt bytes with
              | Some size when size >= 0 && eol + 1 + size <= String.length raw ->
                  loop (eol + size + 2) (Other :: acc) (remaining - 1)
              | _ -> Error "Malformed object entry in git cat-file --batch")
          | _ -> loop (eol + 1) (Missing :: acc) (remaining - 1))
  in
  loop 0 [] count

let cat_file_batch ?(timeout = 60.) ?cwd ?(limit = 67_108_864) specs =
  if specs = [] then Lwt.return (Ok [])
  else
    let input = String.concat "" (List.map (fun s -> s ^ "\n") specs) in
    let command = ("git", [| "git"; "cat-file"; "--batch" |]) in
    Lwt.catch
      (fun () ->
        Lwt_process.with_process ?cwd ~timeout ~stderr:`Dev_null command (fun proc ->
            let output = Buffer.create 65536 in
            let too_large = ref false in
            let rec read () =
              let* chunk = Lwt_io.read ~count:8192 proc#stdout in
              if chunk = "" then Lwt.return_unit
              else if Buffer.length output + String.length chunk > limit then (
                too_large := true;
                proc#terminate;
                Lwt.return_unit)
              else (
                Buffer.add_string output chunk;
                read ())
            in
            let write =
              Lwt.catch
                (fun () ->
                  let* () = Lwt_io.write proc#stdin input in
                  Lwt_io.close proc#stdin)
                (fun _ -> Lwt.return_unit)
            in
            let* () = Lwt.join [ read (); write ] in
            let+ status = proc#status in
            if !too_large then Error "Batch output exceeded size limit"
            else
              match status with
              | Unix.WEXITED 0 -> parse_batch (Buffer.contents output) (List.length specs)
              | _ -> Error "git cat-file --batch failed"))
      (fun ex -> Lwt.return (Error (Printexc.to_string ex)))
