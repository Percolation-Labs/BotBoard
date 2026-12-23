let source () = Store.source_commit "HEAD"

let dirty_paths () =
  let raw =
    Process.git_raw
      ~env:[ ("GIT_OPTIONAL_LOCKS", "0") ]
      [ "status"; "--porcelain=v1"; "-z"; "--untracked-files=normal" ]
  in
  let rec parse acc = function
    | [] -> List.rev acc
    | "" :: rest -> parse acc rest
    | entry :: rest when String.length entry >= 4 ->
        let path = String.sub entry 3 (String.length entry - 3) in
        let rest =
          if entry.[0] = 'R' || entry.[0] = 'C' then match rest with _ :: tail -> tail | [] -> []
          else rest
        in
        parse (path :: acc) rest
    | _ :: rest -> parse acc rest
  in
  if raw = "" then [] else parse [] (String.split_on_char '\000' raw)

let summarize paths =
  let shown = List.filteri (fun i _ -> i < 5) paths in
  let extra = List.length paths - List.length shown in
  let text = String.concat ", " shown in
  if extra > 0 then text ^ Printf.sprintf " (+%d more)" extra else text

let record holder commit check outcome =
  Client.execute ~operation:None (Request.Evidence { holder; commit; check; outcome })
  |> Response.json

let command argv =
  try
    let result = Process.run argv in
    prerr_string result.stdout;
    prerr_string result.stderr;
    flush stderr;
    if Process.succeeded result then None else Some (Process.diagnostic result)
  with Fault.E fault -> Some (snd (Fault.explain fault))

let unchanged commit =
  try
    let changed_head = source () <> commit in
    let dirty = dirty_paths () in
    if (not changed_head) && dirty = [] then None
    else if dirty = [] then Some "HEAD or working tree changed while the check ran (HEAD moved)"
    else Some ("HEAD or working tree changed while the check ran (" ^ summarize dirty ^ ")")
  with Fault.E fault -> Some (snd (Fault.explain fault))

let execute holder check argv =
  let commit = source () in
  (match dirty_paths () with
  | [] -> ()
  | dirty ->
      Fault.conflict
        ("Commit the working tree before running a recorded check (" ^ summarize dirty ^ ")"));
  ignore (record holder commit check Domain.Skipped);
  let failure = match command argv with None -> unchanged commit | Some _ as error -> error in
  let outcome = if failure = None then Domain.Passed else Domain.Failed in
  let receipt = record holder commit check outcome in
  match failure with
  | None -> receipt
  | Some message ->
      Fault.conflict ("Check failed; failed evidence recorded for " ^ commit ^ ": " ^ message)

let run ~operation = function
  | "check" :: "run" :: project :: card :: agent :: attempt :: check :: "--" :: (_ :: _ as argv) ->
      if operation <> None then
        Fault.invalid "check run does not accept --operation; command execution is not retried";
      let actor : Action.actor = { project; card; agent } in
      Some (execute { Action.actor; attempt } check argv)
  | "check" :: "run" :: _ ->
      Fault.invalid "Use bb check run PROJECT CARD AGENT ATTEMPT CHECK -- COMMAND ARG..."
  | _ -> None
