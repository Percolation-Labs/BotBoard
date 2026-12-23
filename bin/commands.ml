let groups =
  [
    ( "studio",
      "Open BotBoard Studio for this project",
      [ ("[--port 1024..65535] [--no-open]", "Launch the bundled schematic and project browser") ]
    );
    ( "board",
      "Inspect and connect to a board",
      [
        ( "init [project] [--bare] [--remote origin]",
          "Start a default project; --bare creates only the board" );
        ("status", "Show cards, holders, check results and messages");
        ("audit <project> [reviewer...]", "Replay PLAN-1 history against the local board and source");
        ("open", "Open a local HTML snapshot in your browser");
        ("export <file.html>", "Save a standalone HTML snapshot to a new file");
      ] );
    ( "project",
      "Register a project and its policy",
      [
        ("init [project]", "Start a shell project with shared-tree defaults");
        ("register <project> <bundle-dir> <map.json>", "Create a project; refuses an existing ID");
        ("configure", "Apply edited .botboard/project.json and bundle to the local project");
        ("configure --purge", "Apply edited map and prune deleted unheld files during active work");
        ( "configure <project> --map <map.json> [--purge]",
          "Update the file/module map and preserve the accepted policy" );
        ( "configure <project> <bundle-dir> <map.json> [--purge]",
          "Explicitly update an existing project" );
      ] );
    ( "coordinator",
      "Connect local work listeners",
      [
        ("join <project> <agent>", "Request work once per live lease or report a vacancy");
        ( "register <project> <claude|codex> [--current|--session UUID]",
          "Lease the role and send work to the selected AI" );
        ("renew <project>", "Extend the local coordinator lease by one day");
        ("release <project>", "Stop local AI activation and release this lease");
        ("reset <project>", "Start a fresh AI session for pending work");
        ("watch <project>", "Stream changed coordinator inboxes as JSON lines");
        ("enable <project> /absolute/program [args...]", "Activate a trusted local handler");
        ("disable <project>", "Stop future activations");
        ("wake <project>", "Retry delivery and wake listeners");
        ("status <project>", "Inspect the queue and local handler");
      ] );
    ( "agent",
      "Name the people or agents doing work",
      [
        ("next <project> <agent> <module>...", "Wait for and claim one matching open card");
        ( "register <project> <agent> <name> [--model MODEL]",
          "Register an agent and declare its model/version" );
        ( "guide <project> <agent>",
          "Read current assignments, pinned rules and coordination context" );
      ] );
    ( "card",
      "Move an outcome through its lifecycle",
      [
        ( "list <project> [--state STATE] [--agent ID] [--module NAME]",
          "List unfinished work and next commands; --state all includes completed cards" );
        ("create <project> <card> <title> <acceptance> <module>...", "Create open work");
        ( "claim <project> <card> <agent>",
          "Start or recover your live attempt; use result.holding.attempt" );
        ( "reopen <project> <card> <agent> <delivery-commit> <reason>",
          "Explicitly reopen a matching completed delivery, preserving history" );
        ("wait <project> <card> <agent> <attempt> <reason>", "Record an impediment");
        ("resume <project> <card> <agent> <attempt>", "Resume held work");
        ("renew <project> <card> <agent> <attempt>", "Extend your live claim lease");
        ("finish <project> <card> <agent> <attempt> <commit>", "Complete with required evidence");
        ( "release <project> <card> <agent> <attempt> <scratch-dir>",
          "Checkpoint drafts and release responsibility" );
        ("restore <project> <card> <new-dir>", "Restore a checkpoint into private scratch");
      ] );
    ( "resource",
      "Hold an exact file or interface",
      [
        ( "acquire <project> <card> <agent> <attempt> file <path>...",
          "Acquire all named files or none, in one board commit" );
        ( "acquire <project> <card> <agent> <attempt> --staged",
          "Acquire all staged paths, including both sides of renames" );
        ( "acquire <project> <card> <agent> <attempt> --module <module>",
          "Acquire the registered module's files within the card's scope" );
        ("acquire <project> <card> <agent> <attempt> contract <module>", "Record contract ownership");
      ] );
    ( "check",
      "Run a local check or record an external result",
      [
        ( "correct <project> <agent> <evidence-operation> <failed|skipped> <reason>",
          "Correct an overstated current check; never creates a pass" );
        ( "run <project> <card> <agent> <attempt> <check> -- <command> [args...]",
          "Run on clean committed source and record the actual outcome" );
        ( "record <project> <card> <agent> <attempt> <commit> <check> <passed|failed|skipped>",
          "Save passed, failed or skipped for an exact commit; does not run checks" );
      ] );
    ( "plan",
      "Submit validated planning messages",
      [
        ("schematic <project> <card> <agent> <attempt> <commit> <detail>", "Start a design cycle");
        ( "design <project> <card> <agent> <attempt> <commit> <reviewer>...",
          "Name the exact design and required reviewers" );
        ( "agree|object|proposal|open|iteration <project> <card> <agent> <attempt> <commit> <detail>",
          "Record a phase under your own live attempt" );
        ( "retract <project> <agent> <operation> <reason>",
          "Explicitly retract your own planning message" );
      ] );
    ( "ci",
      "Record and inspect aggressive rebase-CI breaks",
      [
        ( "break <project> <kind> <card> <agent> <commit> <detail>",
          "Record a durable ci.break.v1 event \
           (rebase_conflict|post_rebase_fail|main_broken|flaky_check|purge_blocked|boundary_escape|promise_breach)"
        );
        ("breaks <project>", "List recorded ci.break.v1 events for root-cause learning");
      ] );
    ( "message",
      "Communicate through durable board records",
      [
        ("send <project> <agent> <target> <text>", "Send to an agent or all");
        ("list <project>", "Read durable messages");
      ] );
    ( "instructions",
      "Read the project’s working rules and skills",
      [
        ("export <project> <new-dir>", "Copy the registered rules into a new directory for reading");
      ] );
    ( "guard",
      "Check staged files against active live holds before a commit (SHARED-TREE-1)",
      [
        ( "<project> [agent] [--quiet]",
          "Refuse unheld paths; --quiet emits nothing and preserves exit status" );
      ] );
  ]

let guidance = function
  | "check" ->
      "\n\
       How it fits\n\
      \  Run your project’s checks against the committed source first.\n\
      \  Record the actual outcome for that commit and your current attempt.\n\
      \  The card’s completion policy uses these results when you finish.\n\n\
       Example\n\
      \  git rev-parse HEAD\n\
      \  bb check record demo greeting ada greeting-1 <commit> unit-tests passed\n\n\
       Use check run PROJECT CARD AGENT ATTEMPT CHECK -- COMMAND ARG... to run\n\
       a local command and record its outcome. It requires a clean working tree,\n\
       invalidates the previous result before launch and refuses a pass if source changes.\n\
       Command output goes to stderr; a failed check returns nonzero.\n\
       check record stores your report; it does not execute or authenticate the check.\n"
  | "guard" ->
      "\n\
       How it fits\n\
      \  Every staged path (added, modified, deleted, both sides of a rename)\n\
      \  must be held as a file resource by an active live attempt (SHARED-TREE-1).\n\
      \  Committing staged files held by another live agent is legal and expected.\n\
      \  Unmapped new files are refused until the project map includes them.\n\
      \  Exit 0 passes, 3 refuses, 2 bad project/agent, 4 board or index unreadable.\n\n\
       Install as a pre-commit hook (never overwrites an existing hook)\n\
      \  git config botboard.agent ada\n\
      \  hook=\"$(git rev-parse --git-path hooks)/pre-commit\"; [ -e \"$hook\" ] ||\n\
      \    { printf '#!/bin/sh\\nexec bb guard demo\\n' > \"$hook\" && chmod +x \"$hook\"; }\n\n\
       The hook is cooperative: git commit --no-verify bypasses it,\n\
       and Git does not authenticate the agent name.\n"
  | "instructions" ->
      "\n\
       What you get\n\
      \  The project’s selected working rules, settings and skill documents.\n\
      \  They explain how agents should coordinate and work on this project.\n\n\
       Example\n\
      \  bb instructions export demo ../demo-instructions\n\n\
       Read manifest.json for the skill entrypoints. The destination must be new.\n\
       This exports the current project selection; existing attempts may pin older rules.\n"
  | _ -> ""

let group_help name =
  let name = match name with "evidence" -> "check" | "bundle" -> "instructions" | x -> x in
  match List.find_opt (fun (g, _, _) -> g = name) groups with
  | None -> None
  | Some (g, description, rows) ->
      let rows =
        List.map (fun (usage, meaning) -> "  bb " ^ g ^ " " ^ usage ^ "\n     " ^ meaning) rows
      in
      let guidance = guidance g in
      let guidance = if guidance = "" then "" else "\n\n" ^ String.trim guidance in
      Some
        ("bb " ^ g ^ " — " ^ description ^ "\n\n" ^ String.concat "\n\n" rows ^ guidance
       ^ "\n\nGlobal options go before the command; see bb --help.\n")

let overview () =
  let rows = List.map (fun (g, d, _) -> Printf.sprintf "  %-13s %s" g d) groups in
  "bb — a Git-backed board for shared work\n\nUsage: bb [options] <group> <command>\n\n"
  ^ String.concat "\n" rows
  ^ "\n\n\
     Start here\n\
    \  bb board init\n\
    \  bb board status\n\
    \  bb card --help\n\n\
     Output\n\
    \  --json                 Stable JSON for scripts\n\
    \  --pretty               Readable text, including when piped\n\
    \  --color auto|always|never\n\
    \                         Auto uses colour in a terminal; NO_COLOR is respected\n\
    \  --operation <id>       Stable mutation ID for safe retries\n\
    \  --help, -h             Help for this command group\n\
    \  --version              Installed version\n\n\
     Terminal output is readable by default; pipes retain JSON.\n\
     Legacy commands such as bb status and bb claim remain aliases.\n\
     Default init creates editable rules and an empty source root if needed.\n\
     No worktrees. Claims expire; renew, or anyone may claim expired work.\n"

let help = function
  | [ "init"; "--help" ] | [ "board"; "init"; "--help" ] | [ "project"; "init"; "--help" ] ->
      Some
        "bb init [project] [--remote origin]\n\n\
         Creates editable .botboard rules and a registered default project.\n\
         Uses verified completion, a 20-card limit and one shared working tree.\n\
         Adds AGENTS.md only if absent. An unborn source gets an empty root commit;\n\
         existing files and the Git index stay untouched. Repeated init preserves setup.\n\
         Use bb board init --bare for board-only initialization.\n\
         Edit .botboard/project.json and run bb project configure to apply changes.\n"
  | [ "audit"; "--help" ] | [ "audit"; "-h" ] | [ "board"; "audit"; "--help" ] ->
      Some
        "bb board audit <project> [reviewer...]\n\n\
         Replays PLAN-1 planning history from the local board and source commits\n\
         without modifying Git refs or requiring Python.\n\
         Append reviewer IDs to require an exact reviewer roster.\n\
         Pass --json to print the full replayed event log (keep private).\n"
  | [] | [ "--help" ] | [ "-h" ] | [ "help" ] -> Some (overview ())
  | [ g ] | [ g; "--help" ] | [ g; "-h" ] | [ "help"; g ] -> group_help g
  | _ -> None

let normalize = function
  | "board" :: (("init" | "status" | "audit") as command) :: args -> command :: args
  | "card"
    :: (("claim" | "wait" | "resume" | "renew" | "finish" | "reopen" | "hand-back" | "restore") as
        command)
    :: args ->
      command :: args
  | "card" :: "release" :: args -> "hand-back" :: args
  | "resource" :: "acquire" :: args -> "acquire" :: args
  | ("check" | "evidence") :: "record" :: args -> "evidence" :: args
  | "check" :: "correct" :: args -> "correct-evidence" :: args
  | "message" :: "send" :: args -> "say" :: args
  | "message" :: "list" :: args -> "messages" :: args
  | ("instructions" | "bundle") :: "export" :: args -> "bundle" :: args
  | args -> args
