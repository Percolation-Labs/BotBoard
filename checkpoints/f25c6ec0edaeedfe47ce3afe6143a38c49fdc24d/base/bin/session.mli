(** Local session handoff and discovery (SESSION-1). No session ID goes into Git. *)
val select : string -> string list -> string option
(** Resolve an explicit UUID or the selected provider's environment. Fail closed on missing ID. *)

val join : Botboard.Domain.t -> project:string -> agent:string -> string
(** A registered participant requests work once per active lease. Vacancy grants no authority. *)
