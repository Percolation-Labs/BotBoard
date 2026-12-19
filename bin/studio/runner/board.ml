open Lwt.Syntax

let capture tool args =
  let command = (tool, Array.of_list (tool :: args)) in
  Lwt_process.with_process_in ~timeout:10. ~stdin:`Dev_null ~stderr:`Dev_null
    command (fun process ->
      let* output = Lwt_io.read process#stdout in
      let* status = process#status in
      match status with
      | Unix.WEXITED 0 -> Lwt.return (String.trim output)
      | _ -> Lwt.fail_with (tool ^ " unavailable"))

let bb () = Option.value (Sys.getenv_opt "BB_BIN") ~default:"bb"

let read project =
  let+ raw = capture (bb ()) [ "--json"; "board"; "status" ] in
  let board = Yojson.Safe.from_string raw in
  let open Yojson.Safe.Util in
  let state = member "state" board in
  ignore (to_list (member "cards" state));
  ignore (to_list (member "projects" state)
    |> List.find_opt (fun row -> member "id" row = `String project));
  board

let head () = capture "git" [ "rev-parse"; "--verify"; "HEAD" ]

let exercise project board =
  let open Yojson.Safe.Util in
  let holder card =
    if
      member "project" card = `String project
      && member "id" card = `String "exercise"
      && member "status" card = `String "doing"
    then
      let holding = member "holding" card in
      if member "agent" holding = `String "studio" then
        to_string_option (member "attempt" holding)
      else None
    else None
  in
  board |> member "state" |> member "cards" |> to_list |> List.find_map holder

let record ~project ~commit ~check ~attempt verdict =
  let+ raw =
    capture (bb ())
      [
        "--json";
        "check";
        "record";
        project;
        "exercise";
        "studio";
        attempt;
        commit;
        check;
        verdict;
      ]
  in
  let open Yojson.Safe.Util in
  let result = member "result" (Yojson.Safe.from_string raw) in
  member "commit" result = `String commit
  && member "check" result = `String check
  && member "outcome" result = `String verdict
