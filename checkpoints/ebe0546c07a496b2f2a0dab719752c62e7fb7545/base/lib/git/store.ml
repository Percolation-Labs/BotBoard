type t = { remote : string option; reference : string }
type publication = Accepted | Verify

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

let connect ?remote () =
  ignore (Process.git [ "rev-parse"; "--git-dir" ]);
  let reference = Option.value ~default:"refs/heads/botboard" (config "botboard.ref") in
  if
    (not (String.starts_with ~prefix:"refs/heads/" reference))
    || reference = "refs/heads/main" || reference = "refs/heads/master"
  then Fault.invalid "Board ref must be a dedicated branch";
  ignore (Process.git [ "check-ref-format"; reference ]);
  (match Process.run [ "git"; "symbolic-ref"; "-q"; reference ] with
  | { status = Unix.WEXITED 0; _ } -> Fault.invalid "Board ref must not be symbolic"
  | { status = Unix.WEXITED 1; _ } -> ()
  | result -> Fault.io (Process.diagnostic result));
  (match Process.run [ "git"; "symbolic-ref"; "-q"; "HEAD" ] with
  | { status = Unix.WEXITED 0; stdout = current; _ } when String.trim current = reference ->
      Fault.invalid "Board ref cannot be the checked-out source branch"
  | _ -> ());
  let remote = match remote with Some _ -> remote | None -> config "botboard.remote" in
  Option.iter
    (fun name ->
      Domain.id name;
      ignore (Process.git [ "remote"; "get-url"; "--"; name ]))
    remote;
  { remote; reference }

let configure remote =
  Option.iter (fun name -> ignore (Process.git [ "config"; "botboard.remote"; name ])) remote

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
           let kind =
             if mode = "040000" then "tree" else if mode = "160000" then "commit" else "blob"
           in
           mode ^ " " ^ kind ^ " " ^ oid ^ "\t" ^ name ^ "\000")
         entries)
  in
  Process.git ~input [ "mktree"; "-z" ]

let source_commit spec =
  let oid = Process.git [ "rev-parse"; "--verify"; "--end-of-options"; spec ^ "^{commit}" ] in
  if String.contains oid '\n' then Fault.invalid "Expected one source commit";
  oid

let source_identity commit =
  if Process.git [ "rev-parse"; "--is-shallow-repository" ] = "true" then
    Fault.invalid "Source identity requires complete history; run git fetch --unshallow first";
  let root = Process.git [ "rev-list"; "--max-parents=0"; commit ] in
  if String.contains root '\n' then Fault.invalid "Source history must have one root commit";
  Domain.oid root;
  root

let members oid =
  Process.git_raw [ "ls-tree"; "--full-tree"; "-z"; oid ]
  |> String.split_on_char '\000'
  |> List.filter (fun row -> row <> "")
  |> List.map (fun row ->
      let tab = String.index row '\t' in
      let name = String.sub row (tab + 1) (String.length row - tab - 1) in
      match String.sub row 0 tab |> String.split_on_char ' ' with
      | [ mode; _; oid ] -> (mode, oid, name)
      | _ -> Fault.invalid "Invalid board tree entry")

let replace name mode oid entries =
  (mode, oid, name) :: List.filter (fun (_, _, key) -> key <> name) entries

let attach entries (prefix, oid) =
  match String.split_on_char '/' prefix with
  | [ container; name ] ->
      let children =
        match List.find_opt (fun (_, _, key) -> key = container) entries with
        | None -> []
        | Some ("040000", existing, _) -> members existing
        | Some _ -> Fault.invalid "Board attachment container must be a tree"
      in
      let child = tree (replace name "040000" oid children) in
      replace container "040000" child entries
  | _ -> Fault.invalid "Invalid board attachment path"

let commit t ~parent ~state ~event ~trees =
  let entries = Option.fold ~none:[] ~some:members parent in
  let entries = replace "state.json" "100644" (blob (Json.encode (Codec.encode state))) entries in
  let entries = replace "event.json" "100644" (blob (Json.encode event)) entries in
  let root = tree (List.fold_left attach entries trees) in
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
  Process.git ~env:identity ~input:"BotBoard transition\n" args

let publish t ~parent ~candidate =
  let args =
    match t.remote with
    | Some remote ->
        [ "push"; "--quiet"; "--no-follow-tags"; remote; candidate ^ ":" ^ t.reference ]
    | None ->
        [ "update-ref"; "--no-deref"; t.reference; candidate; Option.value ~default:"" parent ]
  in
  try
    let result = Process.run ("git" :: args) in
    if Process.succeeded result then Ok (match t.remote with None -> Accepted | Some _ -> Verify)
    else Error (Process.diagnostic result)
  with Fault.E (Fault.Io message) -> Error message
