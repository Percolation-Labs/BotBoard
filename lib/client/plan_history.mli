type record = {
  operation : string;
  parent : string;
  args : string list;
  attached : Json.t list;
  row : Json.t;
}

val read : string -> string * record array
(** Read one project's records in first-parent order from the configured board. Validate
    initialization and continuity across all projects. Return authority and records without changing
    refs, index or working tree. *)

val read_at : project:string -> tip:string -> record array
(** Read a pinned accepted tip without consulting a mutable board ref. Validate the same
    initialization and continuity as [read]. *)
