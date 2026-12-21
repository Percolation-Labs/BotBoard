val run : operation:string option -> string list -> Json.t option
(** CHECK-RUN-1: handle [check run PROJECT CARD AGENT ATTEMPT CHECK -- COMMAND ARG...]. Require
    clean committed source; invalidate earlier evidence for this named check before launching argv.
    Record the actual outcome, refusing success on source drift. Output from the command goes to
    stderr. Failure records failed evidence and raises [Fault.Conflict]; launch/read errors cannot
    produce a pass. No automatic retry or caller-supplied operation ID. Unrelated commands return
    [None]. *)
