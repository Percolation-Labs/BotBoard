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
  let args = ["bb"; "--json"; "--operation"; op; "card"; "create"; project;
              id; title; acceptance] @ modules in
  Lwt_process.with_process_in ~timeout:12. ~stdin:`Dev_null ~stderr:`Dev_null
    ("bb", Array.of_list args) (fun p ->
      let* raw = Lwt_io.read p#stdout in
      let+ status = p#status in
      if status <> Unix.WEXITED 0 then false
      else
        let response = Yojson.Safe.from_string raw in
        let result = member "result" response in
        Catalog.str "operation_id" response = op
        && Catalog.str "id" result = id && Catalog.str "project" result = project
        && Catalog.str "status" result = "open" && member "holding" result = `Null)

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

let handle s action body =
  Lwt_mutex.with_lock s.lock (fun () ->
    handle s action body (fun () ->
      if action = "create_card" then create s body else command s action body))
