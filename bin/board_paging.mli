val render :
  ?size:int -> label:string -> opening:string -> closing:string -> (string * string) list -> string
(** Search text and escaped HTML per record. Opening/closing are renderer-owned markup with one
    data-items container. Only the first page is live HTML; remaining records are inert JSON. *)

val list : ?size:int -> label:string -> (string * string) list -> string
val table : label:string -> string list -> (string * string list) list -> string

val json : Yojson.Basic.t -> string
(** JSON safe inside an HTML script element, including embedded closing tags. *)

val panel : string -> string
(** Defer a panel's markup, retaining its first pages as a script-disabled fallback. *)

val disclosure : string -> string
(** Defer rich disclosure contents until opened, retaining a script-disabled fallback. *)
