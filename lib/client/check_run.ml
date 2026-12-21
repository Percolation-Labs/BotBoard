let source () = Store.source_commit "HEAD"

let clean () =
  Process.git_raw
    ~env:[ ("GIT_OPTIONAL_LOCKS", "0") ]
    [ "status"; "--porcelain=v1"; "-z"; "--untracked-files=normal" ]
  = ""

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
    if source () = commit && clean () then None
    else Some "HEAD or working tree changed while the check ran"
  with Fault.E fault -> Some (snd (Fault.explain fault))

let execute holder check argv =
  let commit = source () in
  if not (clean ()) then Fault.conflict "Commit the working tree before running a recorded check";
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
