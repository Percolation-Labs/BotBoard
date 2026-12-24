let event_kind = function
  | "project" :: "register" :: _ -> "project.registered"
  | "project" :: "configure" :: _ -> "project.configured"
  | "agent" :: "register" :: _ -> "agent.registered"
  | "card" :: "create" :: _ -> "card.created"
  | "claim" :: _ -> "card.claimed"
  | "wait" :: _ -> "card.waited"
  | "resume" :: _ -> "card.resumed"
  | "renew" :: _ -> "lease.renewed"
  | "hand-back" :: _ -> "checkpoint.created"
  | "finish" :: _ -> "card.finished"
  | "acquire" :: _ -> "resource.acquired"
  | "evidence" :: _ -> "check.recorded"
  | "reopen" :: _ -> "card.reopened"
  | "correct-evidence" :: _ -> "evidence.corrected"
  | "coordinator" :: _ -> "coordinator.changed"
  | "say" :: _ -> "message.sent"
  | _ -> ""

let valid_ci_break_kinds =
  [
    "rebase_conflict";
    "post_rebase_fail";
    "main_broken";
    "flaky_check";
    "purge_blocked";
    "boundary_escape";
    "promise_breach";
  ]

let ci_break_kind = function
  | "say" :: _ :: _ :: _ :: body :: _ -> (
      match String.split_on_char ' ' body |> List.filter (( <> ) "") with
      | "ci.break.v1" :: kind :: _ when List.mem kind valid_ci_break_kinds -> Some kind
      | _ -> None)
  | _ -> None

let request_project args =
  let index =
    match args with ("agent" | "project" | "card" | "ci") :: _ -> 2 | _ -> 1
  in
  Option.value (List.nth_opt args index) ~default:""

let utf8_prefix size s =
  if size <= 0 then ""
  else if String.length s <= size then s
  else
    let rec boundary i =
      if i > 0 && Char.code s.[i] land 0xc0 = 0x80 then boundary (i - 1) else i
    in
    String.sub s 0 (boundary size)
