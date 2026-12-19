open Botboard

let uuid value =
  let valid i = function
    | '-' -> List.mem i [ 8; 13; 18; 23 ]
    | '0' .. '9' | 'a' .. 'f' | 'A' .. 'F' -> not (List.mem i [ 8; 13; 18; 23 ])
    | _ -> false
  in
  if
    String.length value <> 36
    || not (List.for_all (fun i -> valid i value.[i]) (List.init 36 Fun.id))
  then Fault.invalid "Expected a saved session UUID";
  Some value

let select provider = function
  | [] -> None
  | [ "--session"; id ] -> uuid id
  | [ "--current" ] -> (
      let key =
        match provider with
        | "claude" -> "CLAUDE_CODE_SESSION_ID"
        | "codex" -> "CODEX_THREAD_ID"
        | _ -> Fault.invalid "Expected claude or codex"
      in
      match Sys.getenv_opt key with
      | Some id when id <> "" -> uuid id
      | _ -> Fault.invalid ("Missing " ^ key ^ ". Use --session UUID for a saved conversation."))
  | _ -> Fault.invalid "Expected --current or --session UUID"

let join (state : Domain.t) ~project ~agent =
  if not (List.exists (fun (a : Domain.agent) -> a.project = project && a.id = agent) state.agents)
  then Fault.invalid "Register the agent first";
  match Role.current state project with
  | Some r when Role.live ~now:(Clock.now ()) r ->
      if agent = "coordinator" then "coordinator"
      else
        let operation =
          "join-" ^ Digest.to_hex (Digest.string (String.concat ":" [ project; r.token; agent ]))
        in
        let request =
          Request.Message
            {
              project;
              actor = agent;
              target = "coordinator";
              text = "I am available for work. Which open card should I pick up?";
            }
        in
        if List.exists (fun (m : Domain.message) -> m.id = operation) state.messages then
          "already_joined"
        else (
          ignore (Client.execute ~operation:(Some operation) request);
          "introduced")
  | _ -> "vacant"
