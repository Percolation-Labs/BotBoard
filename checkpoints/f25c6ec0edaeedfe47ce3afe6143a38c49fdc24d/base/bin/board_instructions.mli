type t = { previews : Yojson.Basic.t list; surfaces : string option }

val load : string -> t
(** Read one immutable instruction tree with a single Git cat-file batch. Preview each regular file
    at a UTF-8 boundary up to 16 KiB; report truncation without altering the stored bundle. *)
