val describe :
  authority:string -> board_commit:string -> Domain.t -> project:string -> agent:string -> Json.t
(** Read-only briefing from one accepted snapshot (V1-13, v0 presentation). Reject unknown
    projects/agents. Keep attempt policy pins distinct from the current project selection; never
    infer acknowledgments from message prose. Commands are argv templates, not effects. No source,
    board or policy writes. *)
