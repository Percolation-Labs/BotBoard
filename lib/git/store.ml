type t = { remote : string option; reference : string }

let config key =
  match Process.run [ "git"; "config"; "--get"; key ] with
  | { status = Unix.WEXITED 0; stdout = s; _ } -> Some (String.trim s)
  | { status = Unix.WEXITED 1; _ } -> None
  | result -> Fault.io (Process.diagnostic result)

let rec has_metadata directory =
  let marker = Filename.concat directory ".git" in
  let exists =
    try
      ignore (Unix.lstat marker);
      true
    with Unix.Unix_error (Unix.ENOENT, _, _) -> false
  in
  let parent = Filename.dirname directory in
  exists || (parent <> directory && has_metadata parent)

let ensure_repository ~create =
  match Process.run [ "git"; "rev-parse"; "--git-dir" ] with
  | { status = Unix.WEXITED 0; _ } -> false
  | result ->
      let error = Process.diagnostic result in
      let explicit =
        List.exists
          (fun key -> Sys.getenv_opt key <> None)
          [ "GIT_DIR"; "GIT_WORK_TREE"; "GIT_COMMON_DIR" ]
      in
      if explicit || has_metadata (Sys.getcwd ()) then Fault.io (String.trim error);
      if not create then
        Fault.invalid
          "Remote initialization needs a Git repository and configured remote. Run bb board init \
           first, then git remote add origin <url>.";
      ignore (Process.git [ "init"; "--quiet" ]);
      true

let connect () =
  ignore (Process.git [ "rev-parse"; "--git-dir" ]);
  let reference = Option.value ~default:"refs/heads/botboard" (config "botboard.ref") in
  if
    (not (String.starts_with ~prefix:"refs/heads/" reference))
    || reference = "refs/heads/main" || reference = "refs/heads/master"
  then Fault.invalid "Board ref must be a dedicated branch";
  ignore (Process.git [ "check-ref-format"; reference ]);
  (match Process.run [ "git"; "symbolic-ref"; "-q"; "HEAD" ] with
  | { status = Unix.WEXITED 0; stdout = current; _ } when String.trim current = reference ->
      Fault.invalid "Board ref cannot be the checked-out source branch"
  | _ -> ());
  { remote = config "botboard.remote"; reference }

let configure remote =
  (match remote with
  | None -> ()
  | Some name ->
      Domain.id name;
      ignore (Process.git [ "remote"; "get-url"; name ]);
      ignore (Process.git [ "config"; "botboard.remote"; name ]));
  ignore (connect ())

let authority t = Option.value ~default:"local" t.remote ^ ":" ^ t.reference

let content spec =
  match Process.run [ "git"; "show"; spec ] with
  | { status = Unix.WEXITED 0; stdout = s; _ } -> s
  | result -> Fault.io (Process.diagnostic result)

let read t =
  let tip =
    match t.remote with
    | None -> (
        match Process.run [ "git"; "rev-parse"; "--verify"; "--quiet"; t.reference ] with
        | { status = Unix.WEXITED 0; stdout = s; _ } -> Some (String.trim s)
        | { status = Unix.WEXITED 1; _ } -> None
        | result -> Fault.io (Process.diagnostic result))
    | Some remote ->
        let result = Process.run [ "git"; "ls-remote"; "--refs"; remote; t.reference ] in
        if not (Process.succeeded result) then Fault.io (Process.diagnostic result);
        let listing = result.stdout in
        if String.trim listing = "" then None
        else
          let oid = List.hd (String.split_on_char '\t' (String.trim listing)) in
          ignore
            (Process.git [ "fetch"; "--quiet"; "--no-tags"; "--no-write-fetch-head"; remote; oid ]);
          Some oid
  in
  Option.map (fun oid -> (oid, Codec.decode (Json.parse (content (oid ^ ":state.json"))))) tip

let blob data = Process.git ~input:data [ "hash-object"; "-w"; "--stdin" ]

let tree entries =
  let input =
    String.concat ""
      (List.map
         (fun (mode, oid, name) ->
           if String.contains name '/' || String.contains name '\000' then
             Fault.invalid "Invalid tree entry";
           let kind = if mode = "040000" then "tree" else "blob" in
           mode ^ " " ^ kind ^ " " ^ oid ^ "\t" ^ name ^ "\000")
         entries)
  in
  Process.git ~input [ "mktree"; "-z" ]

let source_commit spec =
  let oid = Process.git [ "rev-parse"; "--verify"; "--end-of-options"; spec ^ "^{commit}" ] in
  if String.contains oid '\n' then Fault.invalid "Expected one source commit";
  oid

let commit t ~parent ~state ~event ~trees =
  let index = Filename.temp_file "bb-index-" "" in
  Sys.remove index;
  Fun.protect
    ~finally:(fun () -> if Sys.file_exists index then Sys.remove index)
    (fun () ->
      let env = [ ("GIT_INDEX_FILE", index) ] in
      ignore
        (Process.git ~env
           (match parent with None -> [ "read-tree"; "--empty" ] | Some p -> [ "read-tree"; p ]));
      let add path data =
        ignore
          (Process.git ~env [ "update-index"; "--add"; "--cacheinfo"; "100644"; blob data; path ])
      in
      add "state.json" (Json.encode (Codec.encode state));
      add "event.json" (Json.encode event);
      List.iter
        (fun (prefix, oid) ->
          ignore (Process.git ~env [ "read-tree"; "--prefix=" ^ prefix ^ "/"; oid ]))
        trees;
      let root = Process.git ~env [ "write-tree" ] in
      let identity =
        [
          ("GIT_AUTHOR_NAME", "BotBoard");
          ("GIT_AUTHOR_EMAIL", "bb@localhost");
          ("GIT_COMMITTER_NAME", "BotBoard");
          ("GIT_COMMITTER_EMAIL", "bb@localhost");
        ]
      in
      let args = [ "commit-tree"; root ] @ match parent with None -> [] | Some p -> [ "-p"; p ] in
      ignore t;
      Process.git ~env:identity ~input:"BotBoard transition\n" args)

let publish t ~parent ~candidate =
  let args =
    match t.remote with
    | Some remote -> [ "push"; "--quiet"; remote; candidate ^ ":" ^ t.reference ]
    | None -> [ "update-ref"; t.reference; candidate; Option.value ~default:"" parent ]
  in
  try
    let result = Process.run ("git" :: args) in
    if Process.succeeded result then Ok () else Error (Process.diagnostic result)
  with Fault.E (Fault.Io message) -> Error message
