type t = { previews : Yojson.Basic.t list; surfaces : string option }

let files tree =
  Botboard.Process.git_raw [ "ls-tree"; "--full-tree"; "-rz"; tree ]
  |> String.split_on_char '\000'
  |> List.filter (fun row -> row <> "")
  |> List.map (fun row ->
      let tab = String.index row '\t' in
      let name = String.sub row (tab + 1) (String.length row - tab - 1) in
      match String.sub row 0 tab |> String.split_on_char ' ' with
      | [ ("100644" | "100755"); "blob"; oid ] -> (name, oid)
      | _ -> Botboard.Fault.invalid "Instruction tree contains a non-regular file")

let preview content =
  let length = String.length content in
  let stop = ref (min length 16384) in
  while !stop > 0 && !stop < length && Char.code content.[!stop] land 0xc0 = 0x80 do
    decr stop
  done;
  (String.sub content 0 !stop, !stop < length)

let load tree =
  let files = files tree in
  if files = [] then { previews = []; surfaces = None }
  else
    let input = String.concat "" (List.map (fun (_, oid) -> oid ^ "\n") files) in
    let batch = Botboard.Process.git_raw ~input [ "cat-file"; "--batch" ] in
    let offset = ref 0 in
    let surfaces = ref None in
    let previews =
      List.map
        (fun (path, oid) ->
          let ending = String.index_from batch !offset '\n' in
          let header = String.sub batch !offset (ending - !offset) |> String.split_on_char ' ' in
          let size =
            match header with
            | [ actual; "blob"; size ] when actual = oid -> int_of_string size
            | _ -> Botboard.Fault.io "Cannot read instruction blob"
          in
          let raw = String.sub batch (ending + 1) size in
          if path = "surfaces.json" then surfaces := Some raw;
          let content, truncated = preview raw in
          offset := ending + size + 2;
          `Assoc
            [
              ("path", `String path);
              ("content", `String content);
              ("bytes", `Int size);
              ("truncated", `Bool truncated);
            ])
        files
    in
    { previews; surfaces = !surfaces }
