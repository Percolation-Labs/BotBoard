type action =
 | Project of Domain.project
 | Configure of Domain.project
 | Agent of string * string * string
 | Create of string * string * string * string * string list
 | Claim of string * string * string
 | Work of string * string * string * string * string * string
 | Acquire of string * string * string * string * string * string
 | Evidence of string * string * string * string * string * string * string
 | Message of string * string * string * string
type result = { state: Domain.t; output: Json.t }
val apply : operation:string -> action -> Domain.t -> result
val find_card : Domain.t -> string -> string -> Domain.card
