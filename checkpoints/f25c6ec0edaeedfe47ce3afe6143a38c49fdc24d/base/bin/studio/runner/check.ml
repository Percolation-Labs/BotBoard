open Lwt.Syntax

type target = Dune of string | Node of string

let resolve = function
  | "studio" -> Some (Dune "test/focus_test.exe")
  | "domain" -> Some (Dune "runner/test_runner.exe")
  | "canvas" -> Some (Node "web/test.mjs")
  | "voice" -> Some (Node "voice/test.mjs")
  | _ -> None

let exec ?cwd tool args =
  Lwt_process.exec ?cwd ~timeout:60. ~stdin:`Dev_null ~stderr:`Dev_null
    ~stdout:`Dev_null
    (tool, Array.of_list (tool :: args))

let require tool args =
  let* status = exec tool args in
  match status with
  | Unix.WEXITED 0 -> Lwt.return_unit
  | _ -> Lwt.fail_with "Cannot prepare archive"

let rec remove path =
  match (Unix.lstat path).st_kind with
  | Unix.S_DIR ->
      Array.iter
        (fun file -> remove (Filename.concat path file))
        (Sys.readdir path);
      Unix.rmdir path
  | _ -> Unix.unlink path

let execute cwd target =
  match target with
  | Dune exe ->
      let source = Filename.chop_extension exe ^ ".ml" in
      if not (Sys.file_exists (Filename.concat cwd source)) then
        Lwt.fail_with "Missing check"
      else exec ~cwd "dune" [ "exec"; "--root"; "."; exe ]
  | Node script ->
      let modules = Filename.concat (Sys.getcwd ()) "node_modules" in
      if not (Sys.file_exists (Filename.concat cwd script)) then
        Lwt.fail_with "Missing check"
      else if not (Sys.is_directory modules) then
        Lwt.fail_with "Install dependencies"
      else (
        Unix.symlink modules (Filename.concat cwd "node_modules");
        exec ~cwd "node" [ script ])

let run commit target =
  let temp = Filename.temp_dir "studio-" "" in
  let archive = Filename.concat temp "source.tar" in
  let cwd = Filename.concat temp "source" in
  Lwt.finalize
    (fun () ->
      Unix.mkdir cwd 0o700;
      let* () =
        require "git" [ "archive"; "--format=tar"; "-o"; archive; commit ]
      in
      let* () = require "tar" [ "-xf"; archive; "-C"; cwd ] in
      execute cwd target)
    (fun () ->
      remove temp;
      Lwt.return_unit)
