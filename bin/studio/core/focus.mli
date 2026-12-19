type view = {
  selected : string;
  layout : string;
  pending : string;
  query : string;
  results : string list;
}
(** Pure, shared selection rules. Empty selected denotes the overview. *)

type error = Stale | Invalid of string

val initial : view
val matches : string -> string -> bool

val apply :
  view ->
  current:int ->
  revision:int ->
  action:string ->
  target:string ->
  query:string ->
  layout:string ->
  known:bool ->
  hits:string list ->
  (view, error) result
(** Compare revision and selected target before interpreting any scoped verb. *)
