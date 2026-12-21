val render : color:bool -> command:string list -> Yojson.Basic.t -> string
(** Read-only rendering; sanitizes stored text before writing terminal controls. *)
