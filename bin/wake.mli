type t
(** Private, machine-local notifications. The board never supplies an executable. *)

val local : unit -> t
val signal : t -> unit
val generation : t -> string
val enabled : t -> bool
val bind : t -> string -> string list -> unit
val unbind : t -> string -> unit
val describe : t -> string -> Yojson.Basic.t

val deliver : t -> project:string -> force:bool -> Yojson.Basic.t -> unit
(** Coalesce unchanged work. Run one trusted handler per project at a time. New notifications
    replace the pending inbox, never a Git receipt. WAKE-SIGNAL-1: signalled handlers record 128
    plus the native POSIX signal number in [last_exit]. *)

val manage : t -> string -> string -> string list -> unit
val role : t -> string -> Botboard.Role.t option -> Yojson.Basic.t
