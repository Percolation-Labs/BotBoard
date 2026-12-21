val renderer :
  Yojson.Basic.t ->
  Yojson.Basic.t list ->
  Yojson.Basic.t list ->
  Yojson.Basic.t list ->
  Yojson.Basic.t ->
  string
(** Build project-local indexes for declared boundaries, held resources, historical evidence and
    receipt-backed attempts. Render scope, contracts, pinned rules and exact recorded checks. *)
