type t = Yojson.Basic.t

val obj : (string * t) list -> t
val str : string -> t
val arr : t list -> t
val field : string -> t -> t
val string : t -> string
val integer : t -> int
val list : t -> t list
val fields : t -> (string * t) list
val optional : string -> t -> t option
val parse : string -> t
val encode : t -> string
