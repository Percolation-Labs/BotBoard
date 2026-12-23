open Lwt.Syntax

exception Invalid = Experiment_types.Invalid

let invalid message = raise (Invalid message)

let cache_root =
  Filename.concat (Filename.get_temp_dir_name ())
    (Printf.sprintf "botboard-studio-experiments-%d" (Unix.getuid ()))

let ensure_dir path =
  let check_owner stat =
    if stat.Unix.st_kind <> Unix.S_DIR then
      invalid "Experiment cache path is not a directory";
    if stat.Unix.st_uid <> Unix.getuid () || stat.Unix.st_perm land 0o077 <> 0 then
      invalid "Experiment cache directory must be owned by you with 0700 permissions"
  in
  try check_owner (Unix.lstat path)
  with Unix.Unix_error (Unix.ENOENT, _, _) ->
    Unix.mkdir path 0o700;
    check_owner (Unix.lstat path)

let rec remove_tree path =
  try
    match (Unix.lstat path).Unix.st_kind with
    | Unix.S_DIR ->
        Array.iter (fun name -> remove_tree (Filename.concat path name)) (Sys.readdir path);
        Unix.rmdir path
    | _ -> Unix.unlink path
  with _ -> ()

let url_parts url =
  let prefix = "https://github.com/" in
  if not (String.starts_with ~prefix url) then
    invalid "Use an HTTPS GitHub repository URL";
  let parts =
    String.sub url (String.length prefix)
      (String.length url - String.length prefix)
    |> String.trim |> String.split_on_char '/'
  in
  match parts with
  | [ owner; raw_name ] when owner <> "" && raw_name <> "" ->
      let valid_char c =
        (c >= 'a' && c <= 'z')
        || (c >= 'A' && c <= 'Z')
        || (c >= '0' && c <= '9')
        || c = '-' || c = '_'
      in
      let valid_name =
        String.for_all (fun c -> valid_char c || c = '.') raw_name
      in
      if not (String.for_all valid_char owner && valid_name) then
        invalid "Use https://github.com/owner/repository";
      let name =
        if Filename.check_suffix raw_name ".git" then
          Filename.chop_suffix raw_name ".git"
        else raw_name
      in
      if name = "." || name = ".." then invalid "Invalid repository name";
      (owner, name)
  | _ -> invalid "Use https://github.com/owner/repository"

let process ?(timeout = 30.) ?cwd args =
  let command = ("git", Array.of_list ("git" :: args)) in
  Lwt_process.with_process_in ?cwd ~timeout ~stdin:`Dev_null ~stderr:`Dev_null
    command (fun process ->
      let output = Buffer.create 4096 in
      let rec read () =
        let* chunk = Lwt_io.read ~count:8192 process#stdout in
        if chunk = "" then Lwt.return_unit
        else if Buffer.length output + String.length chunk > 67_108_864 then
          Lwt.fail
            (Invalid "Git history output is too large for this experiment")
        else (
          Buffer.add_string output chunk;
          read ())
      in
      let* () = read () in
      let+ status = process#status in
      match status with
      | Unix.WEXITED 0 -> String.trim (Buffer.contents output)
      | _ ->
          invalid
            "Git could not read this repository. Check the URL and try again.")

let resolve_revision ~root revision =
  let rev = String.trim revision in
  if
    rev = "" || String.length rev > 256 || rev.[0] = '-'
    || String.exists (fun c -> Char.code c < 32 || Char.code c = 127) rev
  then invalid "Invalid Git revision";
  let* oid =
    process ~timeout:15. ~cwd:root
      [ "rev-parse"; "--verify"; "--end-of-options"; rev ^ "^{commit}" ]
  in
  let hex = function '0' .. '9' | 'a' .. 'f' -> true | _ -> false in
  if not (List.mem (String.length oid) [ 40; 64 ] && String.for_all hex oid) then
    invalid "Invalid Git revision";
  Lwt.return oid

let analysis ?(revision = "HEAD") ?map_file root =
  let* revision = resolve_revision ~root revision in
  let* raw =
    process ~timeout:120. ~cwd:root
      [
        "log";
        "--first-parent";
        "--no-renames";
        "-z";
        "--pretty=format:%H%x00%at%x00%aI%x00%s%x00";
        "--numstat";
        "--end-of-options";
        revision;
      ]
  in
  let commits = Experiment_history.parse raw |> List.rev in
  let* tree =
    process ~timeout:120. ~cwd:root
      [ "ls-tree"; "-r"; "--name-only"; "-z"; "--end-of-options"; revision ]
  in
  let paths =
    String.split_on_char '\000' tree |> List.filter Experiment_history.file_path
  in
  let packages, boundary_basis, dependency_basis =
    Experiment_boundaries.detect ?map_file root paths
  in
  let classify = Experiment_boundaries.make_classifier packages in
  let usable, no_source, large, labelled =
    Experiment_analysis.split_commits commits
  in
  let latest_date =
    match List.rev commits with c :: _ -> c.Experiment_types.date | [] -> ""
  in
  let cutoff = Experiment_analysis.six_months_before latest_date in
  let train, future =
    List.partition (fun commit -> commit.Experiment_types.date < cutoff) usable
  in
  let all_pairs = Experiment_analysis.pair_counts usable in
  let strong_all = List.filter (fun (_, n) -> n >= 3) all_pairs in
  let structure_info =
    Experiment_structure.analyze ~root ~paths ~packages ~classify ~usable ~strong_pairs:strong_all
  in
  let latent_surfaces = Experiment_surfaces.report ~classify ~all_pairs in
  let* hunk_rework =
    Experiment_rework.analyze ~root ~revision ~classify
      ~file_sizes:structure_info.Experiment_structure.file_sizes
  in
  Lwt.return
    (Experiment_summary.report ~root ~commits ~usable ~no_source ~large
       ~labelled ~paths ~packages ~classify ~boundary_basis ~dependency_basis
       ~cutoff ~train ~future ~structure_info ~latent_surfaces ~hunk_rework)

let with_boards root report =
  let+ boards = Experiment_board.read root in
  match report with
  | `Assoc fields ->
      `Assoc
        (("board_observability", boards)
        :: List.remove_assoc "board_observability" fields)
  | _ -> report

let analyze_local ?(revision = "HEAD") ?map_file root =
  let* report = analysis ~revision ?map_file root in
  with_boards root report

let clone_locked ~refresh ?map_file url =
  let owner, repo = url_parts url in
  let canonical = "https://github.com/" ^ owner ^ "/" ^ repo ^ ".git" in
  let path =
    Filename.concat cache_root (Digest.to_hex (Digest.string canonical))
  in
  ensure_dir cache_root;
  let exists =
    try
      let stat = Unix.lstat path in
      if stat.Unix.st_kind <> Unix.S_DIR then
        invalid "Experiment cache entry is not a directory";
      true
    with Unix.Unix_error (Unix.ENOENT, _, _) -> false
  in
  let* is_repo =
    if not exists then Lwt.return false
    else
      Lwt.catch
        (fun () ->
          let+ git_dir = process ~cwd:path [ "rev-parse"; "--git-dir" ] in
          git_dir = ".git")
        (fun _ -> Lwt.return false)
  in
  let* () =
    if is_repo then Lwt.return_unit
    else if exists then
      invalid "Experiment cache entry exists but is not a Git repository"
    else
      let suffix =
        Printf.sprintf ".clone-%d-%d" (Unix.getpid ())
          (int_of_float (Unix.gettimeofday () *. 1000.))
      in
      let staging = path ^ suffix in
      Lwt.catch
        (fun () ->
          let+ _ =
            process ~timeout:180. ~cwd:cache_root
              [ "clone"; "--no-tags"; "--"; canonical; staging ]
          in
          Unix.rename staging path)
        (fun error ->
          remove_tree staging;
          Lwt.fail error)
  in
  let* remote = process ~cwd:path [ "remote"; "get-url"; "--"; "origin" ] in
  if remote <> canonical then
    invalid "Experiment cache remote does not match this repository URL";
  let* shallow = process ~cwd:path [ "rev-parse"; "--is-shallow-repository" ] in
  if shallow = "true" then
    invalid
      "Repository clone is shallow; the full-history experiment needs all \
       commits";
  let* revision =
    if not refresh then Lwt.return "HEAD"
    else
      let* _ = process ~timeout:180. ~cwd:path [ "fetch"; "--prune"; "origin" ] in
      let* refname =
        Lwt.catch
          (fun () ->
            process ~cwd:path
              [ "symbolic-ref"; "--quiet"; "refs/remotes/origin/HEAD" ])
          (fun _ ->
            let* _ = process ~cwd:path [ "remote"; "set-head"; "origin"; "--auto" ] in
            process ~cwd:path
              [ "symbolic-ref"; "--quiet"; "refs/remotes/origin/HEAD" ])
      in
      let* _ = process ~timeout:60. ~cwd:path [ "checkout"; "--quiet"; "--detach"; refname ] in
      Lwt.return refname
  in
  let* report = analysis ~revision ?map_file path in
  let+ boards = Experiment_board.read path in
  match report with
  | `Assoc fields ->
      `Assoc
        (("repository", `String (owner ^ "/" ^ repo))
        :: ("board_observability", boards)
        :: List.remove_assoc "repository"
             (List.remove_assoc "board_observability" fields))
  | _ -> report

let clone_lock = Lwt_mutex.create ()
let clone ?(refresh = false) ?map_file url =
  Lwt_mutex.with_lock clone_lock (fun () -> clone_locked ~refresh ?map_file url)
