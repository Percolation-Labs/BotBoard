open Lwt.Syntax

let invalid message = raise (Experiment_types.Invalid message)

let string name json =
  match Yojson.Safe.Util.member name json with `String value -> value | _ -> ""

let list name json =
  match Yojson.Safe.Util.member name json with `List rows -> rows | _ -> []

let source_oid value =
  List.mem (String.length value) [ 40; 64 ]
  && String.for_all (function '0' .. '9' | 'a' .. 'f' -> true | _ -> false) value

let git ?(timeout = 30.) root args =
  let+ res = Studio_safe.Git.run ~timeout ~cwd:root args in
  match res with
  | Ok out -> String.trim out
  | Error _ -> invalid "Git could not read the BotBoard event history"

let project_models state project =
  let agents = list "agents" state |> List.filter (fun a -> string "project" a = project) in
  let declared = List.filter (fun a -> string "model" a <> "") agents |> List.length in
  (declared, List.length agents - declared)

let matching_projects root refname =
  let* raw = git root [ "show"; refname ^ ":state.json" ] in
  let state = try Yojson.Safe.from_string raw with _ -> `Null in
  Lwt_list.filter_map_s
    (fun row ->
      let project = string "id" row and source = string "source" row in
      if project = "" || not (source_oid source) then Lwt.return_none
      else
        Lwt.catch
          (fun () ->
            let+ _ = git root [ "cat-file"; "-e"; source ^ "^{commit}" ] in
            let declared, undeclared = project_models state project in
            Some (project, declared, undeclared))
          (fun _ -> Lwt.return_none))
    (list "projects" state)

let bump key counts =
  (key, 1 + Option.value ~default:0 (List.assoc_opt key counts))
  :: List.remove_assoc key counts

let event_counts root refname project =
  let* log =
    git ~timeout:60. root
      [ "log"; "--first-parent"; "-10000"; "--format=%H"; "--end-of-options"; refname ]
  in
  let revisions = String.split_on_char '\n' log |> List.filter (( <> ) "") in
  let specs = List.map (fun rev -> rev ^ ":event.json") revisions in
  let+ batch = Studio_safe.Git.cat_file_batch ~timeout:60. ~cwd:root specs in
  match batch with
  | Error msg -> invalid msg
  | Ok entries ->
      let counts, breaks =
        List.fold_left
          (fun (counts, breaks) entry ->
            match entry with
            | Studio_safe.Git.Blob body -> (
                try
                  let event = Yojson.Safe.from_string body in
                  let request = Yojson.Safe.Util.member "request" event in
                  let args =
                    list "args" request
                    |> List.filter_map (function `String v -> Some v | _ -> None)
                  in
                  if Studio_safe.Board_events.request_project args <> project then
                    (counts, breaks)
                  else
                    let breaks =
                      match Studio_safe.Board_events.ci_break_kind args with
                      | None -> breaks
                      | Some kind -> bump kind breaks
                    in
                    let kind = string "event_kind" event in
                    let kind =
                      if kind = "" then Studio_safe.Board_events.event_kind args else kind
                    in
                    if kind = "" then (counts, breaks) else (bump kind counts, breaks)
                with _ -> (counts, breaks))
            | Missing | Other -> (counts, breaks))
          ([], []) entries
      in
      ( List.sort compare counts,
        List.sort compare breaks,
        List.length revisions,
        List.length revisions = 10000 )

let row root refname (project, declared, undeclared) =
  let+ counts, breaks, scanned, truncated = event_counts root refname project in
  let to_rows xs =
    `List (List.map (fun (k, n) -> `Assoc [ ("kind", `String k); ("count", `Int n) ]) xs)
  in
  let branch = String.split_on_char '/' refname |> List.rev |> List.hd in
  `Assoc
    [
      ("branch", `String branch);
      ("project", `String project);
      ("records_scanned", `Int scanned);
      ("truncated", `Bool truncated);
      ("events", to_rows counts);
      ("ci_breaks", to_rows breaks);
      ("agents_declared", `Int declared);
      ("agents_undeclared", `Int undeclared);
      ( "agent_models",
        `Assoc [ ("declared", `Int declared); ("undeclared", `Int undeclared) ] );
    ]

let read root =
  Lwt.catch
    (fun () ->
      let* raw =
        git root
          [ "for-each-ref"; "--format=%(refname)"; "refs/heads"; "refs/remotes/origin" ]
      in
      let refs =
        String.split_on_char '\n' raw
        |> List.filter (fun name -> name <> "" && not (String.ends_with ~suffix:"/HEAD" name))
      in
      let* rows =
        Lwt_list.map_s
          (fun refname ->
            Lwt.catch
              (fun () ->
                let* projects = matching_projects root refname in
                Lwt_list.map_s (row root refname) projects)
              (fun _ -> Lwt.return []))
          refs
      in
      Lwt.return (`List (List.flatten rows)))
    (fun _ -> Lwt.return (`List []))
