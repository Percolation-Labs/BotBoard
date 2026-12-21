val run : string list -> Json.t option
(** CARD-DISCOVERY-1: handle [card list PROJECT] with optional [--state], [--agent] and [--module]
    filters. Default to unfinished cards, sorted by ID. Read one accepted snapshot without writes;
    return authority, board commit and normal card objects with next-command argv templates. Reject
    unknown identities, duplicate options and malformed filters. Other commands return [None].
    Suggestions require inspection; they neither reserve work nor run checks. *)
