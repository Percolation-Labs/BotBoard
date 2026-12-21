open Lwt.Syntax

let read ~limit req =
  let buffer = Buffer.create (min limit 1024) in
  let rec loop () =
    let* chunk = Dream.read (Dream.body_stream req) in
    match chunk with
    | None -> Lwt.return_some (Buffer.contents buffer)
    | Some bytes when String.length bytes > limit - Buffer.length buffer ->
        Lwt.return_none
    | Some bytes -> Buffer.add_string buffer bytes; loop ()
  in
  Lwt_unix.with_timeout 30. loop
