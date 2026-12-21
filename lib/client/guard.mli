val run : ?multiline:bool -> string list -> Json.t option
(** [multiline] formats one refusal per line; the default preserves JSON-mode diagnostics.
    CLI adapter for [guard <project> [<agent>]]; [None] for other commands. Without [<agent>] the
    identity comes from Git config [botboard.agent]. Reads one accepted board snapshot and the
    staged index, checks the repository is the project's registered source, then applies
    [Commit_guard.decide]. Validates an indexed [.botboard/studio.json] against the indexed project
    map using Studio's shared schema, never unstaged repairs. Read-only: no receipt, board, index or
    worktree change. Returns the checked paths when all pass; raises [Fault.Conflict] listing each
    refused path, [Fault.Invalid] for unknown or missing project/agent or a foreign repository, and
    [Fault.Io] when the board, source history or index cannot be read. Cooperative only:
    [git commit --no-verify] bypasses a hook and Git does not authenticate the agent name. *)
