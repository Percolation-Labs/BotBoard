open Botboard
open Domain

let project state id =
  match List.find_opt (fun (p : project) -> p.id = id) state.projects with
  | Some p -> p
  | None -> Fault.invalid "Unknown project"

let queue state id =
  List.rev state.cards
  |> List.filter (fun (c : card) -> c.project = id && c.status = Open && c.holding = None)

let inbox state id =
  let row (c : card) =
    `Assoc [ ("card", `String c.id); ("modules", `List (List.map (fun m -> `String m) c.modules)) ]
  in
  let message =
    List.fold_left
      (fun last (m : message) ->
        if m.project = id && (m.target = "all" || m.target = "coordinator") then `String m.id
        else last)
      `Null state.messages
  in
  `Assoc
    [
      ("project", `String id); ("open", `List (List.map row (queue state id))); ("message", message);
    ]

let snapshot () = (Client.snapshot ()).state

let notify () =
  try
    let dir = Wake.local () in
    Wake.signal dir;
    if Wake.enabled dir && Sys.getenv_opt "BB_COORDINATOR_CHILD" = None then
      let token = Wake.generation dir in
      let state = snapshot () in
      if Wake.generation dir = token then
        List.iter
          (fun (p : project) -> Wake.deliver dir ~project:p.id ~force:false (inbox state p.id))
          state.projects
  with _ -> ()

let listen dir step =
  notify ();
  let rec wait token ticks =
    if ticks = 0 || Wake.generation dir <> token then scan ()
    else (
      Unix.sleepf 0.2;
      wait token (ticks - 1))
  and scan () =
    let token = Wake.generation dir in
    match step (snapshot ()) with Some result -> result | None -> wait token 25
  in
  scan ()

let watch dir id =
  let previous = ref None in
  listen dir (fun state ->
      ignore (project state id);
      let data = inbox state id in
      if !previous <> Some data then (
        if Wake.enabled dir && Sys.getenv_opt "BB_COORDINATOR_CHILD" = None then
          Wake.deliver dir ~project:id ~force:false data;
        print_endline (Yojson.Basic.to_string data);
        previous := Some data);
      None)

let claim id agent (c : card) =
  let request = Request.Claim { project = id; card = c.id; agent } in
  match Client.execute ~operation:None request with
  | exception Fault.E (Conflict _) -> None
  | receipt ->
      notify ();
      let guide =
        try Client.execute ~operation:None (Request.Guide (id, agent)) |> Response.json
        with Fault.E _ -> `Null
      in
      Some (`Assoc [ ("card", `String c.id); ("claim", Response.json receipt); ("guide", guide) ])

let next dir id agent modules =
  listen dir (fun state ->
      let p = project state id in
      if modules = [] || not (List.for_all (fun m -> List.mem_assoc m p.modules) modules) then
        Fault.invalid "Specify one or more known modules";
      if not (List.exists (fun (a : agent) -> a.project = id && a.id = agent) state.agents) then
        Fault.invalid "Register the agent first";
      queue state id
      |> List.find_map (fun (c : card) ->
          if List.exists (fun m -> List.mem m modules) c.modules then claim id agent c else None))

let control dir action id args =
  let state = snapshot () in
  ignore (project state id);
  let data = inbox state id in
  let result = ref [] in
  (match (action, args) with
  | "join", [ agent ] ->
      let outcome = Session.join state ~project:id ~agent in
      result := [ ("join", `String outcome) ];
      notify ()
  | ("register" | "renew" | "release" | "reset"), _ ->
      Wake.manage dir id action args;
      if action <> "release" then Wake.deliver dir ~project:id ~force:true data
  | "enable", _ ->
      Wake.bind dir id args;
      Wake.deliver dir ~project:id ~force:true data
  | "disable", [] -> Wake.unbind dir id
  | "wake", [] ->
      Wake.signal dir;
      Wake.deliver dir ~project:id ~force:true data
  | "status", [] -> ()
  | _ -> Fault.invalid "See bb coordinator --help");
  let current = if action = "status" then state else snapshot () in
  let lease = Role.current current id in
  `Assoc
    (!result
    @ [
        ("inbox", inbox current id);
        ("handler", Wake.describe dir id);
        ("role", Wake.role dir id lease);
        ( "pending",
          `Bool (match lease with None -> false | Some r -> Role.batch current r <> None) );
      ])

let run = function
  | [ "coordinator"; "watch"; id ] -> Some (watch (Wake.local ()) id)
  | "coordinator" :: action :: id :: args -> Some (control (Wake.local ()) action id args)
  | "agent" :: "next" :: id :: agent :: modules -> Some (next (Wake.local ()) id agent modules)
  | _ -> None
