type kind =
  | Rebase_conflict
  | Post_rebase_fail
  | Main_broken
  | Flaky_check
  | Purge_blocked
  | Boundary_escape
  | Promise_breach

type entry = { kind : kind; card : string; commit : string; detail : string }

let kinds =
  [
    ("rebase_conflict", Rebase_conflict);
    ("post_rebase_fail", Post_rebase_fail);
    ("main_broken", Main_broken);
    ("flaky_check", Flaky_check);
    ("purge_blocked", Purge_blocked);
    ("boundary_escape", Boundary_escape);
    ("promise_breach", Promise_breach);
  ]

let valid_kinds = List.map fst kinds

let kind_of_string value =
  match List.assoc_opt value kinds with
  | Some kind -> kind
  | None ->
      Fault.invalid
        ("Unknown CI break kind " ^ value ^ "; expected one of: " ^ String.concat ", " valid_kinds)

let kind_name = function
  | Rebase_conflict -> "rebase_conflict"
  | Post_rebase_fail -> "post_rebase_fail"
  | Main_broken -> "main_broken"
  | Flaky_check -> "flaky_check"
  | Purge_blocked -> "purge_blocked"
  | Boundary_escape -> "boundary_escape"
  | Promise_breach -> "promise_breach"

let is_space = function ' ' | '\t' | '\n' | '\r' | '\x0b' | '\x0c' -> true | _ -> false

let split_ws ?maxsplit s =
  let len = String.length s in
  let rec skip i = if i < len && is_space s.[i] then skip (i + 1) else i in
  let rec word i = if i < len && not (is_space s.[i]) then word (i + 1) else i in
  let rec loop acc remaining i =
    let i = skip i in
    if i >= len then List.rev acc
    else
      match remaining with
      | Some 0 -> List.rev (String.sub s i (len - i) :: acc)
      | _ ->
          let j = word i in
          loop (String.sub s i (j - i) :: acc) (Option.map (fun n -> n - 1) remaining) j
  in
  loop [] maxsplit 0

let is_ci_break body =
  match split_ws ~maxsplit:1 body with "ci.break.v1" :: _ -> true | _ -> false

let format e = String.concat " " [ "ci.break.v1"; kind_name e.kind; e.card; e.commit; e.detail ]

let parse_kind value =
  match List.assoc_opt value kinds with
  | Some kind -> kind
  | None ->
      Fault.conflict
        ("unknown CI break kind " ^ value ^ "; expected one of: " ^ String.concat ", " valid_kinds)

let valid_id value =
  try
    Domain.id value;
    true
  with Fault.E _ -> false

let valid_oid value =
  try
    Domain.oid value;
    true
  with Fault.E _ -> false

let parse body =
  match split_ws ~maxsplit:4 body with
  | [ "ci.break.v1"; raw_kind; card; commit; detail ] ->
      let kind = parse_kind raw_kind in
      if not (valid_id card) then Fault.conflict ("invalid card ID in CI break event: " ^ card);
      if not (valid_oid commit) then
        Fault.conflict ("invalid commit OID in CI break event: " ^ commit);
      let detail = String.trim detail in
      if detail = "" then Fault.conflict "CI break detail must not be blank";
      { kind; card; commit; detail }
  | _ ->
      Fault.conflict
        "malformed CI break event; use bb ci break PROJECT KIND CARD AGENT COMMIT DETAIL"

let validate ~(state : Domain.t) ~project ~target ~text =
  if target <> "all" then Fault.conflict "CI break event must be public to project; send to all";
  let entry = parse text in
  if
    not
      (List.exists (fun (c : Domain.card) -> c.project = project && c.id = entry.card) state.cards)
  then Fault.conflict ("unknown card in CI break event: " ^ entry.card);
  entry

let json ~operation ~actor e =
  Json.obj
    [
      ("operation", Json.str operation);
      ("actor", Json.str actor);
      ("kind", Json.str (kind_name e.kind));
      ("card", Json.str e.card);
      ("commit", Json.str e.commit);
      ("detail", Json.str e.detail);
    ]
