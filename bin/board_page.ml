let output args =
 let channel=Unix.open_process_args_in (List.hd args) (Array.of_list args) in
 let text=Buffer.create 128 in
 (try while true do Buffer.add_string text (input_line channel); Buffer.add_char text '\n' done with End_of_file -> ());
 match Unix.close_process_in channel with Unix.WEXITED 0->String.trim (Buffer.contents text) | _->Botboard.Fault.io ("Command failed: "^List.hd args)
let absolute path = if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path
let write_new path html =
 let fd=Unix.openfile path [Unix.O_WRONLY;Unix.O_CREAT;Unix.O_EXCL] 0o600 in
 let channel=Unix.out_channel_of_descr fd in
 Fun.protect ~finally:(fun ()->close_out_noerr channel) (fun ()->output_string channel html;flush channel)
let cache html =
 let path=output ["git";"rev-parse";"--git-path";"botboard-view.html"] |> absolute in
 let temporary=Filename.temp_file ~temp_dir:(Filename.dirname path) ".bb-view-" ".html" in
 Fun.protect ~finally:(fun ()->if Sys.file_exists temporary then Sys.remove temporary) (fun ()->
  let channel=open_out_bin temporary in
  Fun.protect ~finally:(fun ()->close_out_noerr channel) (fun ()->output_string channel html;flush channel);
  Unix.rename temporary path); path
let open_browser path =
 let opener=if output ["uname";"-s"]="Darwin" then "open" else "xdg-open" in
 try
  let pid=Unix.create_process opener [|opener;path|] Unix.stdin Unix.stderr Unix.stderr in
  match snd (Unix.waitpid [] pid) with Unix.WEXITED 0->() | _->Botboard.Fault.io ("HTML saved at "^path^"; browser launch failed. Open the file manually.")
 with Unix.Unix_error _ -> Botboard.Fault.io ("HTML saved at "^path^"; no desktop opener is available. Open the file manually.")
let timestamp () =
 let t=Unix.gmtime (Unix.time ()) in
 Printf.sprintf "%04d-%02d-%02d %02d:%02d:%02d UTC" (1900+t.Unix.tm_year) (1+t.Unix.tm_mon) t.Unix.tm_mday t.Unix.tm_hour t.Unix.tm_min t.Unix.tm_sec
let run args =
 let request=match args with ["board";"open"]->Some None | ["board";"export";path]->Some (Some path) | _->None in
 match request with None->None | Some destination ->
 let snapshot=Botboard.Client.run ~operation:None ["status"] in
 let html=Board_html.render ~generated_at:(timestamp ()) snapshot in
 let path=match destination with None->cache html | Some path->
   let path=absolute path in
   (try write_new path html with Unix.Unix_error (Unix.EEXIST,_,_)->Botboard.Fault.conflict "Export destination exists; choose a new HTML filename"); path in
 let opened=destination=None in
 if opened then open_browser path;
 Some (`Assoc ["html",`String path;"opened",`Bool opened;"snapshot",`String "Run bb board open again to refresh from Git"])
