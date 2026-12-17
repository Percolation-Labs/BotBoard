type t = Invalid of string | Conflict of string | Io of string

exception E of t

val invalid : string -> 'a
val conflict : string -> 'a
val io : string -> 'a
val explain : t -> int * string
