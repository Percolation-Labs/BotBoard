open Lwt.Syntax
open Yojson.Safe.Util
open Session

let invalid () = reject 400 "Invalid card."
let uncertain () = reject 503 "Card creation unconfirmed. Check Cards before retrying."

let exact keys obj =
  if List.sort compare (List.map fst (to_assoc obj)) <> List.sort compare keys
  then invalid ()

let field key limit obj =
  let text = member key obj |> to_string |> String.trim in
  if text = "" || String.contains text '\000' || not (String.is_valid_utf_8 text)
  then invalid ();
  let rec units pos n =
    if n > limit then invalid ()
    else if pos < String.length text then
      let u = String.get_utf_8_uchar text pos in
      let len = Uchar.utf_decode_length u in
      units (pos + len) (n + if len = 4 then 2 else 1)
  in
  units 0 0;
  text

let validate s body =
  exact ["revision"; "requestId"; "card"] body;
  let card = member "card" body in
  exact ["id"; "title"; "acceptance"; "modules"] card;
  let id = field "id" 32 card in
  let slug = function 'a'..'z' | '0'..'9' | '-' -> true | _ -> false in
  if id.[0] < 'a' || id.[0] > 'z' || not (String.for_all slug id) then invalid ();
  let modules = Catalog.strings "modules" card in
  let allowed m = List.mem m s.modules in
  if modules = [] || not (List.for_all allowed modules)
     || List.sort compare modules <> List.sort_uniq compare modules then invalid ();
  (id, field "title" 160 card, field "acceptance" 2048 card, modules)

let submit project key (id, title, acceptance, modules) =
  let op = "studio-" ^ Digest.to_hex (Digest.string key) in
  let bb = Studio_safe.Git.bb_bin () in
  let args = ["--json"; "--operation"; op; "card"; "create"; project;
              id; title; acceptance] @ modules in
  let+ result = Studio_safe.Git.capture ~timeout:12. bb args in
  match result with
  | Error _ -> false
  | Ok raw ->
      let response = Yojson.Safe.from_string raw in
      let result = member "result" response in
      Catalog.str "operation_id" response = op
      && Catalog.str "id" result = id && Catalog.str "project" result = project
      && Catalog.str "status" result = "open" && member "holding" result = `Null

let review_text body key limit required =
  let value = member key body |> to_string_option |> Option.value ~default:"" |> String.trim in
  if (required && value = "") || String.length value > limit || String.contains value '\000'
     || not (String.is_valid_utf_8 value) then reject 400 ("Invalid review " ^ key ^ ".");
  value

let review_followup s body =
  if member "revision" body |> to_int <> s.revision then stale ();
  let run = review_text body "runId" 128 true in
  let valid_id = function 'a'..'z' | 'A'..'Z' | '0'..'9' | '-' | '_' | '.' -> true | _ -> false in
  if not (String.for_all valid_id run) then reject 400 "Invalid review run ID.";
  let state = review_text body "state" 16 true in
  let status = match state with
    | "pending" -> "running" | "ready" -> "passed" | "failed" -> "failed"
    | _ -> reject 400 "Review state must be pending, ready or failed." in
  let name = review_text body "title" 160 true in
  let summary = review_text body "summary" 512 true in
  let detail = review_text body "detail" 12000 false in
  let context = review_text body "context" 256 false in
  if context <> "" && Catalog.find s.items context = None then reject 400 "Review context is not in the current view.";
  let id = "review/" ^ run in
  let next = { (Catalog.make ~parent:context "claim" id name summary) with status; detail } in
  match List.assoc_opt id s.reviews with
  | Some prior when prior = next -> ()
  | Some prior when prior.status = "running" && status <> "running"
                    && prior.name = name && prior.parent = context ->
      s.reviews <- List.take 32 ((id,next)::List.remove_assoc id s.reviews);
      s.items <- List.map (fun (item : Catalog.item) -> if item.id = id then next else item) s.items;
      publish s ("Review " ^ state ^ ".")
  | Some _ -> reject 409 "Review already exists with different details or a terminal state."
  | None when status = "running" ->
      s.reviews <- List.take 32 ((id,next)::s.reviews);
      s.items <- List.filter (fun (item : Catalog.item) ->
        not (String.starts_with ~prefix:"review/" item.id)) s.items @ List.map snd s.reviews;
      publish s "Review pending."
  | None -> reject 409 "Stage the review as pending before its result arrives."

let create s body =
  if member "revision" body |> to_int <> s.revision then stale ();
  if s.reader <> None then reject 400 "Close the reader first.";
  let ((id, _, _, _) as card) = validate s body in
  let target = "card/" ^ id in
  let exists () = Option.is_some (Catalog.find s.items target) in
  let duplicate () = reject 409 "Card ID already exists." in
  if exists () then duplicate ();
  let* accepted = Lwt.catch
    (fun () -> submit s.project (text body "requestId" 128) card)
    (fun _ -> Lwt.return_false) in
  let* () = Lwt.catch (fun () -> refresh_locked s) (fun _ -> uncertain ()) in
  if not accepted && exists () then duplicate ();
  if not accepted || not (exists ()) then uncertain ();
  navigate s "show" body s.revision target "";
  Lwt.return_unit

let enable_recording s body =
  if member "revision" body |> to_int <> s.revision then stale ();
  if s.reader <> None then reject 400 "Close the reader first.";
  let* result =
    Lwt.catch
      (fun () -> Runner.enable_recording ~project:s.project)
      (fun _ -> Lwt.return_error "Could not enable board recording.")
  in
  match result with
  | Error msg ->
      let reason =
        let trimmed = String.trim msg in
        if trimmed = "" then "Could not enable board recording." else trimmed
      in
      reject 503 reason
  | Ok () ->
      let* () =
        Lwt.catch
          (fun () -> refresh_locked s)
          (fun _ -> Lwt.return_unit)
      in
      publish s "Board recording enabled (agent studio claimed card exercise).";
      Lwt.return_unit

let handle s action body =
  Lwt_mutex.with_lock s.lock (fun () ->
    handle s action body (fun () ->
      if action = "create_card" then create s body
      else if action = "enable_recording" then enable_recording s body
      else if action = "review_followup" then (review_followup s body; Lwt.return_unit)
      else command s action body))
