type t
type publication = Accepted | Verify

val ensure_repository : create:bool -> bool
(** Reuse an existing repository, or initialize the current directory if allowed. Never hide broken
    metadata or explicit Git environment errors. Returns true only when a new repository was
    created; source files/index remain untouched. *)

val connect : ?remote:string -> unit -> t
(** Select and validate an optional remote without changing configuration. Refuse source and
    symbolic board refs. Local publication never dereferences the board ref. *)

val configure : string option -> unit
(** Persist the selected remote after successful initialization; None leaves configuration intact.
*)

val read : t -> (string * Domain.t) option

val commit :
  t ->
  parent:string option ->
  state:Domain.t ->
  event:Json.t ->
  trees:(string * string) list ->
  string

val publish : t -> parent:string option -> candidate:string -> (publication, string) result
(** Local CAS confirms acceptance. Remote push success requires receipt verification at the read
    authority, since Git may configure separate push URLs. *)

val authority : t -> string
val source_commit : string -> string

val source_identity : string -> string
(** Stable source identity requires complete history and a single root. *)

val tree : (string * string * string) list -> string
val blob : string -> string
val content : string -> string
