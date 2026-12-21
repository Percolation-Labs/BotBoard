open Lwt.Syntax

let read = Board.read
let unavailable reason = Lwt.return ("unrecorded", reason)

let report ~project ~commit ~check ~attempt verdict =
  let* recorded =
    Lwt.catch
      (fun () -> Board.record ~project ~commit ~check ~attempt verdict)
      (fun _ -> Lwt.return_false)
  in
  if recorded then Lwt.return (verdict, check ^ " " ^ verdict ^ " · recorded")
  else
    unavailable
      (check ^ " " ^ verdict ^ " locally. Reconcile board before retry.")

let execute ~project ~commit ~check target =
  let* head = Board.head () in
  if head <> commit then unavailable "Source changed. Refresh before running."
  else
    let* board = read project in
    match Board.exercise project board with
    | None -> unavailable "Studio needs an active exercise card."
    | Some attempt -> (
        let* status = Check.run commit target in
        match status with
        | Unix.WEXITED 0 -> report ~project ~commit ~check ~attempt "passed"
        | Unix.WEXITED (126 | 127) -> unavailable "Check tool unavailable."
        | Unix.WEXITED _ -> report ~project ~commit ~check ~attempt "failed"
        | Unix.WSIGNALED _ | Unix.WSTOPPED _ -> unavailable "Check interrupted."
        )

let run ~project ~commit ~check =
  match Check.resolve check with
  | None -> unavailable "Unknown check."
  | Some target ->
      Lwt.catch
        (fun () -> execute ~project ~commit ~check target)
        (function
          | Lwt.Canceled -> Lwt.fail Lwt.Canceled
          | _ ->
              unavailable "Check unavailable. Inspect board, source and tools.")
