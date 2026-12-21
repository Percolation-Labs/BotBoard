val now : unit -> int
(** The observed time for one mutation or briefing, in integer Unix seconds. This is the only clock
    read in the client. Test seam: a nonempty [BOTBOARD_TEST_NOW] (decimal seconds) replaces the
    system clock; an invalid value is [Invalid]. Like every client input, it is trusted under the
    cooperating-client model; it grants no authority beyond what the board accepts. *)
