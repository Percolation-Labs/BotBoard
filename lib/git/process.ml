let read path = let ch=open_in_bin path in Fun.protect ~finally:(fun () -> close_in_noerr ch) (fun () -> really_input_string ch (in_channel_length ch))
let write path data = let ch=open_out_bin path in Fun.protect ~finally:(fun () -> close_out_noerr ch) (fun () -> output_string ch data)
let environment pairs =
  let names=List.map fst pairs in
  let keep s = not (List.mem (List.hd (String.split_on_char '=' s)) names) in
  Array.of_list (List.filter keep (Array.to_list (Unix.environment ())) @ List.map (fun (k,v)->k^"="^v) pairs)
let run ?(env=[]) ?(input="") args =
  let paths=List.init 3 (fun _ -> Filename.temp_file "bb-process-" "") in
  let cleanup () = List.iter (fun p -> try Sys.remove p with Sys_error _ -> ()) paths in
  Fun.protect ~finally:cleanup (fun () ->
    let src=List.nth paths 0 and dst=List.nth paths 1 and err=List.nth paths 2 in
    write src input;
    let fds=[Unix.openfile src [Unix.O_RDONLY] 0;Unix.openfile dst [Unix.O_WRONLY;Unix.O_TRUNC] 0;Unix.openfile err [Unix.O_WRONLY;Unix.O_TRUNC] 0] in
    let pid=Fun.protect ~finally:(fun ()->List.iter Unix.close fds) (fun () ->
      Unix.create_process_env (List.hd args) (Array.of_list args) (environment env) (List.nth fds 0) (List.nth fds 1) (List.nth fds 2)) in
    let _,status=Unix.waitpid [] pid in
    let code=match status with Unix.WEXITED n -> n | _ -> 128 in code,read dst,read err)
let git_raw ?env ?input args =
  match run ?env ?input ("git"::args) with 0,out,_ -> out | _,_,err -> Fault.io (String.trim err)
let git ?env ?input args = String.trim (git_raw ?env ?input args)
let uid () =
  let ch=open_in_bin "/dev/urandom" in
  Fun.protect ~finally:(fun ()->close_in_noerr ch) (fun () ->
    let bytes=really_input_string ch 16 in
    String.concat "" (List.init 16 (fun i -> Printf.sprintf "%02x" (Char.code bytes.[i]))))
