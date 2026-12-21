val describe :
  authority:string ->
  board_commit:string ->
  now:int ->
  Domain.t ->
  project:string ->
  agent:string ->
  Json.t
(** Read-only briefing from one accepted snapshot (V1-13, v0 presentation). Reject unknown
    projects/agents. Keep attempt policy pins distinct from the current project selection; never
    infer acknowledgments from message prose. Commands are argv templates, not effects. No source,
    board or policy writes. [now] is the observed time used only to report lease expiry and
    [idle_seconds] since the last claim or renew; an expired holder is told to renew. *)
