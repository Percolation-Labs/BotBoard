let help =
  "BotBoard — a Git-backed board protocol and OCaml client\n\n\
   Scaffold only. No board, claim, checkpoint or bundle registration operations exist yet.\n\n\
   Usage: botboard [--help | --version]\n\n\
   Protocol drafts: protocol/README.md\n\
   Example working protocol: examples/bundles/shared-tree/\n"

let run = function
  | [] | [ "--help" ] | [ "-h" ] -> print_string help; 0
  | [ "--version" ] -> Printf.printf "botboard %s (%s)\n" Botboard.version Botboard.status; 0
  | _ -> prerr_endline "Unsupported command: this is a scaffold. Run botboard --help."; 2

let () = exit (run (List.tl (Array.to_list Sys.argv)))
