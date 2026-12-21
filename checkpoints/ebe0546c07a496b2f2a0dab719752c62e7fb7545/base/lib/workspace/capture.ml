let rec scan root =
  Array.to_list (Sys.readdir root)
  |> List.sort String.compare
  |> List.map (fun name ->
      Domain.path name;
      let path = Filename.concat root name in
      let info = Unix.lstat path in
      match info.Unix.st_kind with
      | Unix.S_DIR -> ("040000", scan path, name)
      | Unix.S_REG ->
          let bytes = Process.read path in
          let after = Unix.lstat path in
          if
            info.Unix.st_ino <> after.Unix.st_ino
            || info.Unix.st_size <> after.Unix.st_size
            || info.Unix.st_mtime <> after.Unix.st_mtime
            || info.Unix.st_ctime <> after.Unix.st_ctime
          then Fault.conflict ("File changed during capture: " ^ path);
          let mode = if info.Unix.st_perm land 0o111 <> 0 then "100755" else "100644" in
          (mode, Store.blob bytes, name)
      | _ -> Fault.invalid ("Only regular files and directories may be captured: " ^ path))
  |> Store.tree

let directory root =
  if (Unix.lstat root).Unix.st_kind <> Unix.S_DIR then Fault.invalid "Capture needs a directory";
  let first = scan root in
  if first <> scan root then Fault.conflict "Directory changed during capture";
  first

let bundle root =
  let oid = directory root in
  let j = Json.parse (Store.content (oid ^ ":manifest.json")) in
  if Json.string (Json.field "bundle_format" j) <> "0.1-draft" then
    Fault.invalid "Unsupported bundle format";
  if Json.integer (Json.field "protocol_major" j) <> 0 then
    Fault.invalid "Unsupported bundle protocol major";
  let capabilities =
    List.map Json.string (Json.list (Json.field "required_policy_capabilities" j))
  in
  let supported =
    [ "manual-claims/v0"; "exact-file-map/v0"; "explicit-checkpoint/v0"; "commit-evidence/v0" ]
  in
  List.iter
    (fun c ->
      if not (List.mem c supported) then Fault.invalid ("Unsupported bundle capability: " ^ c))
    capabilities;
  let entries =
    Json.string (Json.field "settings" j)
    :: List.map Json.string (Json.list (Json.field "entrypoints" j))
  in
  List.iter
    (fun p ->
      Domain.path p;
      if Process.git [ "cat-file"; "-t"; oid ^ ":" ^ p ] <> "blob" then
        Fault.invalid ("Bundle entry must be a regular file: " ^ p))
    entries;
  let settings = Json.parse (Store.content (oid ^ ":" ^ List.hd entries)) in
  if Json.fields settings <> [ ("workspace", `String "shared-tree") ] then
    Fault.invalid "V0 bundle settings must be {workspace: shared-tree}";
  oid

let checkpoint ~base root =
  let draft = directory root in
  let base = Process.git [ "rev-parse"; base ^ "^{tree}" ] in
  Store.tree [ ("040000", draft, "draft"); ("040000", base, "base") ]

type entry = Directory of string | File of { path : string; mode : int; blob : string }

let exists path =
  try
    ignore (Unix.lstat path);
    true
  with Unix.Unix_error (Unix.ENOENT, _, _) -> false

let restore_entries oid =
  let listing = Process.git_raw [ "ls-tree"; "--full-tree"; "-r"; "-t"; "-z"; oid ^ ":draft" ] in
  String.split_on_char '\000' listing
  |> List.filter (fun row -> row <> "")
  |> List.map (fun row ->
      let tab = String.index row '\t' in
      let header = String.sub row 0 tab |> String.split_on_char ' ' in
      let path = String.sub row (tab + 1) (String.length row - tab - 1) in
      Domain.path path;
      match header with
      | [ "040000"; "tree"; _ ] -> Directory path
      | [ mode; "blob"; blob ] when mode = "100644" || mode = "100755" ->
          File { path; mode = (if mode = "100755" then 0o755 else 0o644); blob }
      | _ -> Fault.invalid "Checkpoint contains unsupported entries")

let rec restore_directory path =
  if exists path then (
    if (Unix.lstat path).Unix.st_kind <> Unix.S_DIR then
      Fault.conflict ("Restore path is not a directory: " ^ path))
  else (
    restore_directory (Filename.dirname path);
    Unix.mkdir path 0o700)

let restore_file target mode content =
  let fd =
    try Unix.openfile target [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL ] mode
    with Unix.Unix_error (Unix.EEXIST, _, _) ->
      Fault.conflict ("Restore path already exists: " ^ target)
  in
  let channel = Unix.out_channel_of_descr fd in
  Fun.protect
    ~finally:(fun () -> close_out_noerr channel)
    (fun () ->
      output_string channel content;
      flush channel;
      Unix.fchmod fd mode)

let restore oid destination =
  if exists destination then Fault.conflict "Restore destination already exists";
  let entries = restore_entries oid in
  Unix.mkdir destination 0o700;
  try
    List.iter
      (function
        | Directory path -> restore_directory (Filename.concat destination path)
        | File { path; mode; blob } ->
            let target = Filename.concat destination path in
            restore_directory (Filename.dirname target);
            restore_file target mode (Store.content blob))
      entries
  with Fault.E (Fault.Io message) ->
    Fault.io ("Restore incomplete; destination retained at " ^ destination ^ ": " ^ message)
