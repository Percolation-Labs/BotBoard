(** Read-only Surface Engineering Observatory extension for BotBoard Studio.
    Supplies objective Git-history, static-import, and test-taxonomy facts so agents can combine
    their own reasoning with fast factual checks without coupling heuristics into Studio core. *)

exception Invalid of string

val analyze_local :
  ?revision:string -> ?map_file:string -> string -> Yojson.Safe.t Lwt.t
(** Analyze a local Git repository at [revision] (default ["HEAD"]), optionally overriding declared
    surface boundaries with [map_file]. *)

val simulate_map :
  ?revision:string ->
  modules:(string * string list) list ->
  string ->
  Yojson.Safe.t Lwt.t
(** Counterfactually replay a local repository under a candidate [modules] surface map without
    modifying [.botboard/project.json]. *)

val clone :
  ?refresh:bool -> ?map_file:string -> string -> Yojson.Safe.t Lwt.t
(** Analyze a cached HTTPS GitHub repository URL. *)
