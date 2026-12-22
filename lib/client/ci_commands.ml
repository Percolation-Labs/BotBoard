let usage () =
  Fault.invalid
    ("Use bb ci break PROJECT KIND CARD AGENT COMMIT DETAIL (kinds: "
    ^ String.concat ", " Ci_break.valid_kinds
    ^ ") or bb ci breaks PROJECT")

let detail value =
  let trimmed = String.trim value in
  if trimmed = "" then Fault.invalid "CI break detail must not be blank";
  trimmed

let record operation project raw_kind card agent commit text =
  List.iter Domain.id [ project; card; agent ];
  let kind = Ci_break.kind_of_string raw_kind in
  let commit =
    try Store.source_commit commit
    with Fault.E _ -> Fault.invalid ("Unknown source commit: " ^ commit)
  in
  let text = Ci_break.format { kind; card; commit; detail = detail text } in
  Client.execute ~operation (Request.Message { project; actor = agent; target = "all"; text })
  |> Response.json

let list project =
  Domain.id project;
  let state = (Client.snapshot ()).state in
  if not (List.exists (fun (p : Domain.project) -> p.id = project) state.projects) then
    Fault.invalid "Unknown project";
  let rows =
    state.messages
    |> List.filter_map (fun (m : Domain.message) ->
        if m.project = project && Ci_break.is_ci_break m.text then
          try Some (Ci_break.json ~operation:m.id ~actor:m.actor (Ci_break.parse m.text))
          with Fault.E _ -> None
        else None)
  in
  Json.obj
    [ ("project", Json.str project); ("count", `Int (List.length rows)); ("breaks", Json.arr rows) ]

let run ~operation = function
  | [ "ci"; "break"; project; kind; card; agent; commit; text ] ->
      Some (record operation project kind card agent commit text)
  | [ "ci"; "breaks"; project ] -> Some (list project)
  | "ci" :: _ -> usage ()
  | _ -> None
