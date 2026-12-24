open Lwt.Syntax

let capture tool args =
  let* result = Studio_safe.Git.capture ~timeout:10. tool args in
  match result with
  | Ok output -> Lwt.return (String.trim output)
  | Error _ -> Lwt.fail_with (tool ^ " unavailable")

let bb = Studio_safe.Git.bb_bin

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
