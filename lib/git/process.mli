(** Run argv without a shell. Additional environment replaces named inherited values. *)
val run : ?env:(string * string) list -> ?input:string -> string list -> int * string * string

(** Exact bytes for NUL-delimited paths and other whitespace-sensitive Git output. *)
val git_raw : ?env:(string * string) list -> ?input:string -> string list -> string
val git : ?env:(string * string) list -> ?input:string -> string list -> string
val read : string -> string
val write : string -> string -> unit
val uid : unit -> string
