type t = Invalid of string | Conflict of string | Io of string

exception E of t

let invalid s = raise (E (Invalid s))
let conflict s = raise (E (Conflict s))
let io s = raise (E (Io s))
let explain = function Invalid s -> (2, s) | Conflict s -> (3, s) | Io s -> (4, s)
