let status name fields = Json.obj (("status", Json.str name) :: fields)

let declared bundle manifest path =
  Domain.path path;
  let entrypoints = Json.field "entrypoints" manifest |> Json.list |> List.map Json.string in
  if not (List.mem path entrypoints) then
    Fault.invalid "Agreement must also be listed in manifest entrypoints";
  let reference = bundle ^ ":" ^ path in
  if Process.git [ "cat-file"; "-t"; reference ] <> "blob" then
    Fault.invalid "Agreement must name a file in the pinned bundle";
  status "declared"
    [
      ("path", Json.str path);
      ("read", Json.arr (List.map Json.str [ "git"; "show"; reference ]));
      ("text", Json.str (Store.content reference));
    ]

let describe bundle =
  try
    let manifest = Store.content (bundle ^ ":manifest.json") |> Json.parse in
    match Json.optional "agreement" manifest with
    | None ->
        status "not_declared"
          [ ("notice", Json.str "This bundle does not declare a working agreement.") ]
    | Some path -> declared bundle manifest (Json.string path)
  with Fault.E error ->
    let _, diagnostic = Fault.explain error in
    status "invalid" [ ("notice", Json.str diagnostic) ]
