let help = {|BotBoard v0 — Git-backed coordination, shared-tree by default.
Usage: bb [--operation ID] COMMAND

  init [--remote origin]                  local or remote authority
  status                                 JSON state and observed revision
  project register PROJECT BUNDLE MAP     register/update configured project
  agent register PROJECT AGENT NAME
  card create PROJECT CARD TITLE ACCEPTANCE MODULE...
  claim PROJECT CARD AGENT                returns attempt = operation_id
  acquire PROJECT CARD AGENT ATTEMPT file|contract RESOURCE
  wait PROJECT CARD AGENT ATTEMPT REASON
  resume PROJECT CARD AGENT ATTEMPT
  evidence PROJECT CARD AGENT ATTEMPT COMMIT CHECK passed|failed|skipped
  finish PROJECT CARD AGENT ATTEMPT COMMIT
  hand-back PROJECT CARD AGENT ATTEMPT SCRATCH_DIR
  restore PROJECT CARD NEW_DIR            export last checkpoint draft
  bundle PROJECT NEW_DIR                 export selected instructions
  say PROJECT AGENT TARGET TEXT           TARGET is agent ID or all
  messages PROJECT

No implicit worktrees, source edits, automatic expiry or test execution.
See protocol/v0.md and examples/v0/ for the contract and walkthrough.
|}
let run args =
  match args with
  | [] | ["--help"] | ["-h"] -> print_string help; 0
  | ["--version"] -> print_endline ("bb "^Botboard.version); 0
  | _ ->
    let operation,args=match args with "--operation"::id::rest -> Some id,rest | _ -> None,args in
    let result=Botboard.Client.run ~operation args in
    print_endline (Yojson.Basic.pretty_to_string result); 0
let () =
  let code=try run (List.tl (Array.to_list Sys.argv)) with
  | Botboard.Fault.E error -> let code,text=Botboard.Fault.explain error in prerr_endline ("bb: "^text); code
  | Sys_error s -> prerr_endline ("bb: "^s); 4
  | Unix.Unix_error (e,fn,arg) -> prerr_endline ("bb: "^fn^" "^arg^": "^Unix.error_message e); 4 in
  exit code
