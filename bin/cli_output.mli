type output = Auto | Json | Pretty
type options = { output : output; color : Terminal.color; operation : string option; quiet : bool }

val parse : string list -> options * string list
(** Parse global options and remove guard-only --quiet. Other arguments retain their order. *)

val help : options -> string -> unit

val result : options -> command:string list -> Yojson.Basic.t -> unit
(** Respect JSON/pretty selection and quiet output without changing the value. *)

val protect : string list -> (unit -> int) -> int
(** CLI-OUTPUT-1: translate known failures to 2/3/4; quiet guard suppresses output, human
    diagnostics preserve separate refusal lines and sanitize terminal controls. *)
