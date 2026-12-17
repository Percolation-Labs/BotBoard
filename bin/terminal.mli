type color = Auto | Always | Never
val enabled : color -> Unix.file_descr -> bool
val safe : string -> string
val paint : bool -> string -> string -> string
val short : string -> string
