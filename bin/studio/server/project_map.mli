type node = {
  id : string;
  module_id : string;
  parent : string;
  name : string;
  summary : string;
  files : string list;
  interfaces : string list;
  checks : string list;
  clauses : string list;
}

type edge = {
  id : string;
  source : string;
  target : string;
  name : string;
  summary : string;
  checks : string list;
}

type t = { modules : string list; nodes : node list; edges : edge list; warning : string }

val load :
  project:Yojson.Safe.t -> topology:Yojson.Safe.t option -> legacy:Yojson.Safe.t option -> t
(** Module roots include all their mapped files. Custom non-root nodes assign
    each file at most once; parents stay in the same module. Invalid custom
    maps return the derived map with a warning. *)

val read : git:(string list -> string Lwt.t) -> commit:string -> t Lwt.t
