let usage () =
  Fault.invalid
    "Use bb plan PHASE PROJECT CARD AGENT ATTEMPT COMMIT DETAIL; design takes REVIEWER...; retract \
     takes PROJECT AGENT OPERATION REASON"

let token value =
  if
    value = ""
    || String.exists
         (function ' ' | '\t' | '\r' | '\n' | '\x0b' | '\x0c' -> true | _ -> false)
         value
  then Fault.invalid "Planning identifiers must be nonempty words"

let detail value =
  if String.trim value = "" then Fault.invalid "Planning detail or reason must not be blank";
  value

let send operation project actor text =
  List.iter token [ project; actor ];
  Client.execute ~operation (Request.Message { project; actor; target = "all"; text })
  |> Response.json

let submit operation phase project card actor attempt commit text =
  List.iter token [ card; attempt ];
  let commit = Store.source_commit commit in
  send operation project actor (String.concat " " [ "plan.v1"; phase; card; attempt; commit; text ])

let run ~operation = function
  | [ "plan"; "retract"; project; actor; receipt; reason ] ->
      token receipt;
      Some (send operation project actor ("plan.v1 retract " ^ receipt ^ " " ^ detail reason))
  | "plan" :: "design" :: project :: card :: actor :: attempt :: commit :: (_ :: _ as reviewers) ->
      List.iter token reviewers;
      Some
        (submit operation "design" project card actor attempt commit (String.concat " " reviewers))
  | [ "plan"; phase; project; card; actor; attempt; commit; text ]
    when List.mem phase [ "schematic"; "proposal"; "agree"; "object"; "open"; "iteration" ] ->
      Some (submit operation phase project card actor attempt commit (detail text))
  | "plan" :: _ -> usage ()
  | _ -> None
