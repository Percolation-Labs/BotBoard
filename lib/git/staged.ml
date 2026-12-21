let malformed () = Fault.io "Unexpected git diff --name-status output"

let rec entries = function
  | [] | [ "" ] -> []
  | status :: rest when status <> "" -> (
      let letter = String.make 1 status.[0] in
      match (letter, rest) with
      | ("R" | "C"), old :: path :: rest when old <> "" && path <> "" ->
          (letter, [ old; path ]) :: entries rest
      | _, path :: rest when path <> "" -> (letter, [ path ]) :: entries rest
      | _ -> malformed ())
  | _ -> malformed ()

let changes () =
  Process.git_raw [ "diff"; "--cached"; "--name-status"; "-z"; "-M"; "--no-ext-diff" ]
  |> String.split_on_char '\000' |> entries

let configured_agent () =
  match Process.run [ "git"; "config"; "--get"; "botboard.agent" ] with
  | { status = Unix.WEXITED 0; stdout; _ } -> Some (String.trim stdout)
  | { status = Unix.WEXITED 1; _ } -> None
  | result -> Fault.io ("git config botboard.agent: " ^ Process.diagnostic result)

let file path =
  let entries =
    Process.git_raw [ "ls-files"; "--stage"; "-z"; "--full-name"; "--"; ":(top,literal)" ^ path ]
    |> String.split_on_char '\000'
    |> List.filter (( <> ) "")
  in
  match entries with
  | [] -> None
  | [ entry ] -> (
      let metadata = List.hd (String.split_on_char '\t' entry) in
      match String.split_on_char ' ' metadata with
      | [ ("100644" | "100755"); oid; "0" ] -> Some (Process.git_raw [ "cat-file"; "blob"; oid ])
      | _ -> Fault.invalid (path ^ ": expected a resolved regular file in the index"))
  | _ -> Fault.invalid (path ^ ": unresolved index entries")
