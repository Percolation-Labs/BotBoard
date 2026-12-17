type t

(** Reuse an existing repository, or initialize the current directory if allowed.
    Never hide broken metadata or explicit Git environment errors. Returns true
    only when a new repository was created; source files/index remain untouched. *)
val ensure_repository : create:bool -> bool
val connect : unit -> t
val configure : string option -> unit
val read : t -> (string * Domain.t) option
val commit : t -> parent:string option -> state:Domain.t -> event:Json.t -> trees:(string * string) list -> string
val publish : t -> parent:string option -> candidate:string -> bool
val authority : t -> string
val source_commit : string -> string
val tree : (string * string * string) list -> string
val blob : string -> string
val content : string -> string
