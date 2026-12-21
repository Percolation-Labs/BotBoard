type result = { status : Unix.process_status; stdout : string; stderr : string }

val run : ?env:(string * string) list -> ?input:string -> string list -> result
(** Run argv without a shell, preserving exact bytes in both output streams. Named environment
    overrides are local to the child. Temp files and file descriptors are released on failure;
    launch errors become Fault.Io. *)

val succeeded : result -> bool
val diagnostic : result -> string
val output : ?env:(string * string) list -> ?input:string -> string list -> string
val git_raw : ?env:(string * string) list -> ?input:string -> string list -> string
val git : ?env:(string * string) list -> ?input:string -> string list -> string
val read : string -> string
val write : string -> string -> unit
val uid : unit -> string
