let read_regular_capped ?(limit = 524_288) path =
  try
    let st = Unix.lstat path in
    if st.Unix.st_kind <> Unix.S_REG || st.Unix.st_size > limit then None
    else
      let ic = open_in_bin path in
      Fun.protect
        ~finally:(fun () -> close_in_noerr ic)
        (fun () ->
          let cap = min st.Unix.st_size limit in
          let buf = Bytes.create cap in
          let rec fill offset =
            if offset >= cap then offset
            else
              let n = input ic buf offset (cap - offset) in
              if n = 0 then offset else fill (offset + n)
          in
          let len = fill 0 in
          Some (Bytes.sub_string buf 0 len))
  with _ -> None

let ensure_private_dir path =
  let check_owner stat =
    if stat.Unix.st_kind <> Unix.S_DIR then Error "Directory path is not a directory"
    else if stat.Unix.st_uid <> Unix.getuid () || stat.Unix.st_perm land 0o077 <> 0 then
      Error "Directory must be owned by you with 0700 permissions"
    else Ok ()
  in
  try check_owner (Unix.lstat path)
  with Unix.Unix_error (Unix.ENOENT, _, _) -> (
    try
      Unix.mkdir path 0o700;
      check_owner (Unix.lstat path)
    with Unix.Unix_error (err, _, _) -> Error (Unix.error_message err))

let rec remove_tree path =
  try
    match (Unix.lstat path).Unix.st_kind with
    | Unix.S_DIR ->
        Array.iter (fun name -> remove_tree (Filename.concat path name)) (Sys.readdir path);
        Unix.rmdir path
    | _ -> Unix.unlink path
  with _ -> ()
