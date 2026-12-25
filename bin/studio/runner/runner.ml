open Lwt.Syntax

type mode = Archive | Worktree

type command = {
  argv : string list;
  cwd : string;
  timeout_seconds : int;
  mode : mode;
}

let read = Board.read
let unavailable reason = Lwt.return ("unrecorded", reason)

let with_output summary output =
  if output = "" then summary else summary ^ "\n" ^ output

let report ~project ~commit ~check ~attempt verdict output =
  let* recorded =
    Lwt.catch
      (fun () -> Board.record ~project ~commit ~check ~attempt verdict)
      (fun _ -> Lwt.return_false)
  in
  if recorded then
    Lwt.return (verdict, with_output (check ^ " " ^ verdict ^ " · recorded") output)
  else
    unavailable
      (with_output
         (check ^ " " ^ verdict ^ " locally. Reconcile board before retry.")
         output)

let interpret ~project ~commit ~check ~attempt (status, output) =
  match status with
  | Unix.WEXITED 0 -> (
      match attempt with
      | Some attempt -> report ~project ~commit ~check ~attempt "passed" output
      | None ->
          Lwt.return
            ( "passed",
              with_output
                (check ^ " passed · local run (not recorded on board)")
                output ))
  | Unix.WEXITED (126 | 127) ->
      unavailable (with_output "Check tool unavailable." output)
  | Unix.WEXITED code -> (
      match attempt with
      | Some attempt -> report ~project ~commit ~check ~attempt "failed" output
      | None ->
          Lwt.return
            ( "failed",
              with_output
                (Printf.sprintf
                   "%s failed (exit %d) · local run (not recorded on board)"
                   check code)
                output ))
  | Unix.WSIGNALED _ | Unix.WSTOPPED _ ->
      unavailable (with_output "Check interrupted or timed out." output)

let execute ~allow_local ~project ~commit ~check target =
  let* head = Board.head () in
  if head <> commit then unavailable "Source changed. Refresh before running."
  else
    let* board = read project in
    match (Board.exercise project board, allow_local) with
    | None, false -> unavailable "Studio needs an active exercise card."
    | attempt, _ -> (
        let* outcome = Check.run commit target in
        match outcome with
        | Error reason -> unavailable reason
        | Ok result -> interpret ~project ~commit ~check ~attempt result)

let to_check_mode = function Archive -> Check.Archive | Worktree -> Check.Worktree

let run_internal ~allow_local ~project ~commit ~check target =
  match target with
  | None ->
      unavailable
        "Unknown check. Declare its command under \"checks\" in \
         .botboard/studio.json."
  | Some target ->
      Lwt.catch
        (fun () -> execute ~allow_local ~project ~commit ~check target)
        (function
          | Lwt.Canceled -> Lwt.fail Lwt.Canceled
          | Failure reason -> unavailable reason
          | _ ->
              unavailable "Check unavailable. Inspect board, source and tools.")

let run ~project ~commit ~check =
  run_internal ~allow_local:false ~project ~commit ~check (Check.resolve check)

let run_command ~(command : command) ~project ~commit ~check =
  let target =
    Some
      (Check.Command
         {
           argv = command.argv;
           cwd = command.cwd;
           timeout = float_of_int command.timeout_seconds;
           mode = to_check_mode command.mode;
         })
  in
  run_internal ~allow_local:true ~project ~commit ~check target
