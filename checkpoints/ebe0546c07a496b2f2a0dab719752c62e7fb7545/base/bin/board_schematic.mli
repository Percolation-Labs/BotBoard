val render : Yojson.Basic.t -> Yojson.Basic.t list -> string
(** Read-only dependency schematic from validated bundle declarations and board card states. No
    inferred imports or implied authority. Browser rendering bounds the visible neighborhood. *)
