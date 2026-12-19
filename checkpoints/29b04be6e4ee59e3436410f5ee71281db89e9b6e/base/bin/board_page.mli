val run : string list -> Yojson.Basic.t option
(** Handles board open/export only. Reads one accepted snapshot, writes a local HTML file,
    optionally launches the OS browser, and never mutates board state. Export refuses existing
    destinations. Open refreshes a managed Git cache. *)
