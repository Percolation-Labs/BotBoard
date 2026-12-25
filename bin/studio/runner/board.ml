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

let run_bb label args =
  let+ result =
    Studio_safe.Git.capture ~timeout:10. (bb ()) ("--json" :: args)
  in
  match result with
  | Ok _ -> Ok ()
  | Error err -> Error ("Failed to " ^ label ^ ": " ^ err)

let first_module proj =
  let open Yojson.Safe.Util in
  match member "modules" proj with
  | `Assoc ((name, _) :: _) -> name
  | `List (`String name :: _) -> name
  | _ -> "project"

let holding_field key card =
  let open Yojson.Safe.Util in
  match member "holding" card with
  | `Assoc _ as holding -> to_string_option (member key holding)
  | _ -> None

let enable_recording ~project =
  let open Yojson.Safe.Util in
  Lwt.catch
    (fun () ->
      let* board = read project in
      let state = member "state" board in
      let proj_opt =
        state |> member "projects" |> to_list
        |> List.find_opt (fun row -> member "id" row = `String project)
      in
      match proj_opt with
      | None ->
          Lwt.return
            (Error ("Project " ^ project ^ " is not registered on the board."))
      | Some proj -> (
          let agents =
            match member "agents" state with `List rows -> rows | _ -> []
          in
          let has_studio =
            List.exists
              (fun row ->
                member "project" row = `String project
                && member "id" row = `String "studio")
              agents
          in
          let* agent_res =
            if has_studio then Lwt.return (Ok ())
            else
              run_bb "register studio agent"
                [
                  "agent";
                  "register";
                  project;
                  "studio";
                  "BotBoard Studio";
                  "--model";
                  "studio";
                ]
          in
          match agent_res with
          | Error _ as err -> Lwt.return err
          | Ok () -> (
              let card_opt =
                state |> member "cards" |> to_list
                |> List.find_opt (fun card ->
                       member "project" card = `String project
                       && member "id" card = `String "exercise")
              in
              match card_opt with
              | None -> (
                  let mod_name = first_module proj in
                  let* create_res =
                    run_bb "create exercise card"
                      [
                        "card";
                        "create";
                        project;
                        "exercise";
                        "Standing boundary verification";
                        "Studio boundary check evidence";
                        mod_name;
                      ]
                  in
                  match create_res with
                  | Error _ as err -> Lwt.return err
                  | Ok () ->
                      run_bb "claim exercise card"
                        [ "card"; "claim"; project; "exercise"; "studio" ])
              | Some card -> (
                  let status =
                    Option.value ~default:""
                      (to_string_option (member "status" card))
                  in
                  match (status, holding_field "agent" card) with
                  | "done", _ ->
                      Lwt.return
                        (Error
                           "Card exercise is already done; reopen or create a \
                            new exercise card.")
                  | "doing", Some "studio" -> Lwt.return (Ok ())
                  | "waiting", Some "studio" -> (
                      match holding_field "attempt" card with
                      | Some attempt ->
                          run_bb "resume exercise card"
                            [
                              "card";
                              "resume";
                              project;
                              "exercise";
                              "studio";
                              attempt;
                            ]
                      | None ->
                          run_bb "claim exercise card"
                            [ "card"; "claim"; project; "exercise"; "studio" ])
                  | ("doing" | "waiting"), Some _ ->
                      Lwt.return
                        (Error "Card exercise is held by another agent.")
                  | _ ->
                      run_bb "claim exercise card"
                        [ "card"; "claim"; project; "exercise"; "studio" ]))))
    (function
      | Lwt.Canceled -> Lwt.fail Lwt.Canceled
      | Failure msg -> Lwt.return (Error msg)
      | Yojson.Json_error msg | Type_error (msg, _) -> Lwt.return (Error msg)
      | exn -> Lwt.return (Error (Printexc.to_string exn)))
