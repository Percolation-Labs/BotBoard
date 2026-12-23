type policy = Commit | Verified | Central
type resource_kind = File | Contract
type outcome = Passed | Failed | Skipped
type card_state = Open | Doing | Waiting | Done

type project = {
  id : string;
  source : string;
  bundle : string;
  modules : (string * string list) list;
  policy : policy;
  cap : int;
  lease : int option;
}

type agent = { project : string; id : string; name : string; model : string option }
type lease = { seconds : int; expires_at : int }

type holding = {
  model : string option;
  agent : string;
  attempt : string;
  bundle : string;
  policy : policy;
  lease : lease option;
  base_commit : string option;
}

type card = {
  project : string;
  id : string;
  title : string;
  acceptance : string;
  modules : string list;
  status : card_state;
  holding : holding option;
  checkpoint : string option;
  reason : string;
}

type resource = {
  project : string;
  card : string;
  attempt : string;
  kind : resource_kind;
  name : string;
}

type evidence = {
  project : string;
  card : string;
  attempt : string;
  commit : string;
  check : string;
  outcome : outcome;
}

type message = { id : string; project : string; actor : string; target : string; text : string }
type receipt = { id : string; request : string; result : Json.t }

type t = {
  projects : project list;
  agents : agent list;
  cards : card list;
  resources : resource list;
  evidence : evidence list;
  messages : message list;
  receipts : receipt list;
}

let empty =
  {
    projects = [];
    agents = [];
    cards = [];
    resources = [];
    evidence = [];
    messages = [];
    receipts = [];
  }

let id x =
  let valid = function 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '-' -> true | _ -> false in
  if String.length x = 0 || String.length x > 64 || not (String.for_all valid x) then
    Fault.invalid ("Invalid ID: " ^ x)

let oid value =
  let hex = function '0' .. '9' | 'a' .. 'f' -> true | _ -> false in
  if (not (List.mem (String.length value) [ 40; 64 ])) || not (String.for_all hex value) then
    Fault.invalid "Expected a full lowercase Git object ID"

let path x =
  let parts = String.split_on_char '/' x in
  if
    (not (Filename.is_relative x))
    || String.exists (fun c -> Char.code c < 32 || Char.code c = 127) x
    || String.contains x '\\'
    || List.exists
         (fun p -> p = "" || p = "." || p = ".." || String.lowercase_ascii p = ".git")
         parts
  then Fault.invalid ("Unsafe project path: " ^ x)

let policy_name = function Commit -> "commit" | Verified -> "verified" | Central -> "central"

let policy = function
  | "commit" -> Commit
  | "verified" -> Verified
  | "central" -> Central
  | x -> Fault.invalid ("Unsupported finish policy: " ^ x)

let default_lease_seconds = 900

let lease_seconds n =
  if n < 60 || n > 2_592_000 then
    Fault.invalid "claim_lease_seconds must be an integer from 60 to 2592000";
  n

let project_input project_id source bundle j =
  id project_id;
  oid source;
  oid bundle;
  List.iter
    (fun (k, _) ->
      if not (List.mem k [ "modules"; "finish_policy"; "max_active_cards"; "claim_lease_seconds" ])
      then Fault.invalid ("Unknown project setting: " ^ k))
    (Json.fields j);
  let modules =
    Json.fields (Json.field "modules" j)
    |> List.map (fun (m, fs) ->
        id m;
        let paths = List.map Json.string (Json.list fs) in
        List.iter path paths;
        (m, paths))
  in
  if modules = [] then Fault.invalid "At least one module is required";
  let all = List.concat_map snd modules in
  if List.length all <> List.length (List.sort_uniq String.compare all) then
    Fault.invalid "A file has multiple module owners";
  let policy =
    match Json.optional "finish_policy" j with None -> Verified | Some p -> policy (Json.string p)
  in
  let cap = match Json.optional "max_active_cards" j with None -> 20 | Some n -> Json.integer n in
  if cap < 1 then Fault.invalid "max_active_cards must be positive";
  let lease =
    Option.map (fun n -> lease_seconds (Json.integer n)) (Json.optional "claim_lease_seconds" j)
  in
  { id = project_id; source; bundle; modules; policy; cap; lease }

let state_name = function
  | Open -> "open"
  | Doing -> "doing"
  | Waiting -> "waiting"
  | Done -> "done"

let card_state = function
  | "open" -> Open
  | "doing" -> Doing
  | "waiting" -> Waiting
  | "done" -> Done
  | _ -> Fault.invalid "Unsupported card state"

let resource_kind_name = function File -> "file" | Contract -> "contract"

let resource_kind = function
  | "file" -> File
  | "contract" -> Contract
  | _ -> Fault.invalid "Resource kind must be file or contract"

let outcome_name = function Passed -> "passed" | Failed -> "failed" | Skipped -> "skipped"

let outcome = function
  | "passed" -> Passed
  | "failed" -> Failed
  | "skipped" -> Skipped
  | _ -> Fault.invalid "Outcome must be passed, failed or skipped"

let model_name value =
  if
    String.trim value = ""
    || String.length value > 128
    || String.exists (fun c -> Char.code c < 32 || Char.code c = 127) value
  then Fault.invalid "Model must be nonblank, at most 128 bytes, without control characters"
