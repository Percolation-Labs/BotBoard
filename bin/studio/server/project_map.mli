type check_mode = Archive | Worktree
type check_clock = Push | Trunk | Full

type check_spec = {
  name : string;
  argv : string list;
  cwd : string;
  timeout_seconds : int;
  mode : check_mode;
  clock : check_clock;
  auto : bool;
  kind : string;
  summary : string;
}

val clock_to_string : check_clock -> string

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
  risks : string list;
}

type edge = {
  id : string;
  source : string;
  target : string;
  name : string;
  summary : string;
  kind : string;
  checks : string list;
  risks : string list;
}

type t = {
  modules : string list;
  nodes : node list;
  edges : edge list;
  checks : check_spec list;
  warning : string;
}

val load :
  project:Yojson.Safe.t -> topology:Yojson.Safe.t option -> legacy:Yojson.Safe.t option -> t
(** Pure shared model, compiled by both the CLI and Studio. Module roots include
    all mapped files. Child nodes are logical views and may reference the same
    file within their module; they grant no ownership. Invalid custom maps return
    the derived map with an explicit rejection warning. *)

val validate : project:Yojson.Safe.t -> topology:Yojson.Safe.t -> (unit, string) result
(** The same schema and diagnostics as [load], without filesystem or Git effects.
    Errors identify the offending node, edge or field where available. *)
