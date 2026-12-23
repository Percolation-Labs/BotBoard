open Yojson.Safe.Util
open Catalog

let encode = Yojson.Safe.to_string
let limit = 4000

(* Cut only at a UTF-8 boundary. The outer JSON encoding is measured separately. *)
let prefix size s =
  if size <= 0 then ""
  else if String.length s <= size then s
  else
    let rec boundary i =
      if i > 0 && Char.code s.[i] land 0xc0 = 0x80 then boundary (i - 1) else i
    in
    String.sub s 0 (boundary size)

let clip n s = if String.length s <= n then s else prefix n s ^ "…"

(* Keep recent logical responses independent of subsequent focus changes. *)
let pages = ref []
let remember raw =
  let key = Digest.to_hex (Digest.string raw) in
  let rec keep bytes = function
    | (k,s)::rest when String.length s <= bytes ->
        (k,s)::keep (bytes-String.length s) rest
    | _ -> [] in
  pages := (key,raw) :: keep (16_777_216-String.length raw)
    (List.take 31 (List.remove_assoc key !pages));
  key ^ ".0"

let page cursor =
  let invalid () = raise (Repository.Invalid "Invalid or expired cursor. Read the current view.") in
  match String.split_on_char '.' cursor with
  | [key;offset] ->
      let raw = match List.assoc_opt key !pages with None -> invalid () | Some s -> s in
      let i = Option.value ~default:(-1) (int_of_string_opt offset) in
      if i < 0 || i >= String.length raw || Char.code raw.[i] land 0xc0 = 0x80 then invalid ();
      let rec fit n =
        let block = String.sub raw i (min (String.length raw - i) (max 4 (n + 4))) in
        let part = prefix n block in
        let part =
          if part <> "" || n >= String.length block then part
          else
            let u = String.get_utf_8_uchar block 0 in
            String.sub block 0 (min (String.length block) (Uchar.utf_decode_length u))
        in
        let next = i + String.length part in
        let tail = if next = String.length raw then [] else
          ["cursor",`String (key ^ "." ^ string_of_int next)] in
        let text = encode (`Assoc (("chunk",`String part)::tail)) in
        if String.length text > limit && n > 4 then fit (n*4/5) else text
      in fit 3900
  | _ -> invalid ()

let pick keys obj =
  List.filter (fun (k,_) -> List.mem k keys) (to_assoc obj)

let shorten size = function
  | `String s -> `String (clip size s)
  | x -> x

let preview item =
  pick ["id";"name";"summary";"status";"parent"] item
  |> List.map (fun (k,v) -> k,shorten 160 v) |> fun fields -> `Assoc fields

let brief_reader r =
  let content = member "content" r |> to_string_option |> Option.value ~default:"" in
  let fields = pick ["sha";"base";"kind";"path"] r
    |> List.map (fun (k,v)-> k,shorten 256 v) in
  let key = if str "kind" r = "files" then "files" else "changed" in
  let sample = match member key r with
    | `List paths -> List.take 5 paths |> List.map (shorten 100)
    | _ -> [] in
  `Assoc (fields @ [key,`List sample; "content",`String (clip 1300 content)])

let fit fields key rows =
  let raw = encode (`Assoc ((key,`List rows)::fields)) in
  if String.length raw <= limit then raw else
  let cursor = remember raw in
  let meta = pick ["revision";"selected";"message";"total";"query";"layout";"pending"] (`Assoc fields)
    |> List.map (fun (k,v)-> k,shorten 260 v) in
  let base = ["more",`Bool true; "cursor",`String cursor] @ meta in
  let render extras xs = encode (`Assoc ((key,`List (List.rev xs))::extras@base)) in
  let extras = match List.assoc_opt "reader" fields with
    | Some r -> ["reader",brief_reader r] | None -> [] in
  let extras = if String.length (render extras []) <= limit then extras else [] in
  let rec fill acc = function
    | [] -> render extras acc
    | x::rest ->
        let next = preview x :: acc in
        if String.length (render extras next) > limit then render extras acc
        else fill next rest in
  if String.length (render [] []) > limit then
    encode (`Assoc (("revision",List.assoc "revision" fields)::List.take 2 base))
  else fill [] rows

let lookup (s:Session.t) key rows =
  let fields = ["revision",`Int s.revision; "selected",`String s.view.selected;
    "message",`String (Printf.sprintf "%d matches." (List.length rows));
    "total",`Int (List.length rows)] in
  fit fields key rows

let file_result name reader =
  let keys = match name with
    | "files" -> ["files";"changed"]
    | "historical" -> ["items"]
    | "diff" -> ["changed";"content"]
    | _ -> ["content"] in
  `Assoc (pick ("kind"::"path"::"sha"::"base"::keys) reader)

let command before name args raw =
  let view = Yojson.Safe.from_string raw in
  let fields = pick ["revision";"selected";"message";"query";"layout";"pending"] view in
  let fields = match member "reader" view with
    | `Null -> fields
    | r -> ("reader",file_result name r)::fields in
  let selected = str "selected" view in
  let items = array "items" view in
  let ids = Hashtbl.create 64 in
  List.iter (fun i -> Hashtbl.replace ids (str "id" i) i) items;
  let get id = Hashtbl.find_opt ids id in
  let changes = List.filter_map (fun i -> match get i.id with
    | Some v when v <> json i && i.id <> selected -> Some v
    | _ -> None) before in
  let requested = match name with
    | "search" -> strings "results" view
    | "show" | "expand" ->
        selected :: List.filter_map (fun i ->
          if selected <> "" && str "parent" i = selected then Some (str "id" i) else None) items
    | "files" | "diff" | "source" | "historical" -> []
    | _ -> [selected] in
  let seen = Hashtbl.create 32 in
  let rows = List.filter (fun row ->
    let key = str "id" row in
    if Hashtbl.mem seen key then false else (Hashtbl.add seen key (); true))
    (List.filter_map get requested @ changes) in
  let more = match name with
    | "discard_draft" -> ["removed",`List [member "target" args]]
    | "search" -> ["results",member "results" view]
    | _ -> [] in
  fit (("total",`Int (List.length rows))::more@fields) "items" rows
