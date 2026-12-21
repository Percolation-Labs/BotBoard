open Lwt.Syntax

let changed = Lwt_condition.create ()
let notify () = Lwt_condition.broadcast changed ()

let stream snapshot =
  let headers =
    [ ("Content-Type", "text/event-stream"); ("Cache-Control", "no-store") ]
  in
  Dream.stream ~headers (fun out ->
      let rec loop update =
        let ready = Lwt_condition.wait changed in
        let body =
          if update then "data: " ^ snapshot () ^ "\n\n" else ": pulse\n\n"
        in
        let* () = Dream.write out body in
        let* () = Dream.flush out in
        let* update =
          Lwt.pick
            [
              Lwt.map (fun () -> true) ready;
              Lwt.map (fun () -> false) (Lwt_unix.sleep 10.);
            ]
        in
        loop update
      in
      Lwt.catch (fun () -> loop true) (fun _ -> Lwt.return_unit))
