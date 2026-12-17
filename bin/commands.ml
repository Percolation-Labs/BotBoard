let groups = [
 "board", "Inspect and connect to a board", [
   "init [--remote origin]", "Create Git if needed, then initialize the board";
   "status", "Show cards, holders, evidence and messages"];
 "project", "Register a project and its policy", [
   "register <project> <bundle-dir> <map.json>", "Register or update project configuration"];
 "agent", "Name the people or agents doing work", [
   "register <project> <agent> <name>", "Register or rename an agent"];
 "card", "Move an outcome through its lifecycle", [
   "create <project> <card> <title> <acceptance> <module>...", "Create open work";
   "claim <project> <card> <agent>", "Start an attempt; its ID is returned";
   "wait <project> <card> <agent> <attempt> <reason>", "Record an impediment";
   "resume <project> <card> <agent> <attempt>", "Resume held work";
   "finish <project> <card> <agent> <attempt> <commit>", "Complete with required evidence";
   "hand-back <project> <card> <agent> <attempt> <scratch-dir>", "Checkpoint drafts and release responsibility";
   "restore <project> <card> <new-dir>", "Restore a checkpoint into private scratch"];
 "resource", "Hold an exact file or interface", [
   "acquire <project> <card> <agent> <attempt> <file|contract> <resource>", "Record resource ownership"];
 "evidence", "Record what was checked", [
   "record <project> <card> <agent> <attempt> <commit> <check> <passed|failed|skipped>", "Record an exact-commit observation"];
 "message", "Communicate through durable board records", [
   "send <project> <agent> <target> <text>", "Send to an agent or all";
   "list <project>", "Read durable messages"];
 "bundle", "Inspect the working instructions", [
   "export <project> <new-dir>", "Export the selected instruction bundle"]
]
let group_help name =
 match List.find_opt (fun (g,_,_)->g=name) groups with
 | None -> None
 | Some (g,description,rows) ->
   let rows=List.map (fun (usage,meaning)->"  bb "^g^" "^usage^"\n     "^meaning) rows in
   Some ("bb "^g^" — "^description^"\n\n"^String.concat "\n\n" rows^"\n\nGlobal options go before the command; see bb --help.\n")
let overview () =
 let rows=List.map (fun (g,d,_)->Printf.sprintf "  %-10s %s" g d) groups in
 "bb — a Git-backed board for shared work\n\nUsage: bb [options] <group> <command>\n\n"^
 String.concat "\n" rows^
 "\n\nStart here\n  bb board init\n  bb board status\n  bb card --help\n\nOutput\n  --json                 Stable JSON for scripts\n  --pretty               Readable text, including when piped\n  --color auto|always|never\n                         Auto uses colour in a terminal; NO_COLOR is respected\n  --operation <id>       Stable mutation ID for safe retries\n  --help, -h             Help for this command group\n  --version              Installed version\n\nTerminal output is readable by default; pipes retain JSON.\nLegacy commands such as bb status and bb claim remain aliases.\nNo worktrees, automatic expiry or implicit source edits.\n"
let help = function
 | [] | ["--help"] | ["-h"] | ["help"] -> Some (overview ())
 | [g] | [g;"--help"] | [g;"-h"] | ["help";g] -> group_help g
 | _ -> None
let normalize = function
 | "board"::("init"|"status" as command)::args -> command::args
 | "card"::("claim"|"wait"|"resume"|"finish"|"hand-back"|"restore" as command)::args -> command::args
 | "resource"::"acquire"::args -> "acquire"::args
 | "evidence"::"record"::args -> "evidence"::args
 | "message"::"send"::args -> "say"::args
 | "message"::"list"::args -> "messages"::args
 | "bundle"::"export"::args -> "bundle"::args
 | args -> args
