open Board_markup

let join xs = String.concat ", " (List.map escape xs)
let scope c = List.map string (rows "modules" c)
let search = Yojson.Basic.to_string

let holder c =
  let h = get "holding" c in
  if h = `Null then "Unheld" else value "agent" h

let group keys records =
  let index = Hashtbl.create 64 in
  List.iter
    (fun record ->
      List.iter
        (fun key ->
          Hashtbl.replace index key (record :: Option.value ~default:[] (Hashtbl.find_opt index key)))
        (keys record))
    records;
  fun key -> List.rev (Option.value ~default:[] (Hashtbl.find_opt index key))

let surface_nodes project cards resources =
  let modules = match get "modules" project with `Assoc xs -> xs | _ -> [] in
  let scoped = group scope cards in
  let owners = Hashtbl.create 128 in
  List.iter
    (fun (name, files) ->
      List.iter (fun path -> Hashtbl.replace owners (string path) name) (list files))
    modules;
  let held =
    group
      (fun r ->
        if value "kind" r = "contract" then [ value "name" r ]
        else Option.to_list (Hashtbl.find_opt owners (value "name" r)))
      resources
  in
  let node (name, files) =
    let paths = List.map string (list files) in
    let permitted = scoped name in
    let body =
      "<article class=surface><h4>" ^ escape name ^ "</h4><p>"
      ^ string_of_int (List.length paths)
      ^ " files · Held resources · "
      ^ string_of_int (List.length (held name))
      ^ "</p><details><summary>Owned files</summary>"
      ^ Board_paging.list ~label:("Files · " ^ name)
          (List.map (fun path -> (path, "<p>" ^ code path ^ "</p>")) paths)
      ^ "</details><details><summary>Permitted cards · "
      ^ string_of_int (List.length permitted)
      ^ "</summary>"
      ^ Board_paging.list ~label:("Cards · " ^ name)
          (List.map
             (fun c ->
               (search c, "<p>" ^ e "id" c ^ " · " ^ e "title" c ^ " · " ^ e "status" c ^ "</p>"))
             permitted)
      ^ "</details></article>"
    in
    (name ^ " " ^ String.concat " " paths, body)
  in
  Board_paging.render ~size:10 ~label:"Modules" ~opening:"<div class=surface-map data-items>"
    ~closing:"</div>" (List.map node modules)

let surfaces project cards resources =
  Board_schematic.render project cards
  ^ "<h4>Ownership explorer</h4><p class=muted>Search modules by name or any owned file path. \
     Expand a module for its exact file map.</p>"
  ^ surface_nodes project cards resources
  ^ "<h4>Permitted surface</h4>"
  ^ Board_paging.table ~label:"Permitted surface" [ "Card"; "Modules"; "Holder" ]
      (List.map (fun c -> (search c, [ e "id" c; join (scope c); escape (holder c) ])) cards)
  ^ "<h4>Held surface</h4>"
  ^ Board_paging.table ~label:"Held surface"
      [ "Kind"; "Resource"; "Card"; "Attempt" ]
      (List.map
         (fun r ->
           (search r, [ e "kind" r; code (value "name" r); e "card" r; code (value "attempt" r) ]))
         resources)
  ^ "<aside>Impact surface · Dependencies and interfaces are optional bundle declarations, not \
     runtime import enforcement. The DAG does not prove semantic independence. Importing a module \
     grants no write authority.</aside>"

let agents agents cards =
  let held = group (fun c -> [ value "agent" (get "holding" c) ]) cards in
  Board_paging.table ~label:"Agents"
    [ "Agent"; "Name"; "Model (self-reported)"; "Current responsibility" ]
    (List.map
       (fun a ->
         let cards = held (value "id" a) in
         ( search a,
           [
             e "id" a;
             e "name" a;
             (if value "model" a = "" then "Undeclared" else e "model" a);
             (if cards = [] then "No held cards"
              else
                Board_paging.list
                  ~label:("Responsibility · " ^ value "id" a)
                  (List.map
                     (fun c ->
                       ( search c,
                         "<p>" ^ e "id" c ^ " · " ^ e "status" c ^ "<br>"
                         ^ code (value "attempt" (get "holding" c))
                         ^ "</p>" ))
                     cards));
           ] ))
       agents)
  ^ "<aside>Registered identities are coordination names, not authenticated users or presence \
     signals. Claims remain held until explicit finish or hand-back; v0 has no automatic \
     expiry.</aside>"

let instructions project =
  Board_paging.list ~label:"Instruction files"
    (List.map
       (fun file ->
         ( value "path" file ^ " " ^ value "content" file,
           "<details><summary>" ^ e "path" file ^ "</summary>"
           ^ (if get "truncated" file = `Bool true then
                "<p>Preview limited to 16 KiB. Use bb instructions export for the complete \
                 file.</p>"
              else "")
           ^ "<pre>" ^ e "content" file ^ "</pre></details>" ))
       (rows "instruction_files" project))

let protocol project cards =
  let pins = List.filter (fun c -> get "holding" c <> `Null) cards in
  "<div class=flow aria-label=\"Protocol stages\"><span>Register<br><small>Agree the map and \
   rules</small></span><b>→</b><span>Claim<br><small>Pin an \
   attempt</small></span><b>→</b><span>Work<br><small>Acquire and \
   coordinate</small></span><b>→</b><span>Check<br><small>Name an exact \
   commit</small></span><b>→</b><span>Finish<br><small>Apply pinned policy</small></span></div>"
  ^ "<div class=policy-boundaries><p><strong>Client enforced</strong><br>Registered scope, \
     cooperative claims and selected completion policy.</p>"
  ^ "<p><strong>Project instructed</strong><br>Interface discipline and language rules in editable \
     language-policy.md.</p>"
  ^ "<p><strong>Externally checked</strong><br>Type checking, import boundaries and behavior tests \
     run by agents and CI. Evidence is reported, not attested.</p></div>"
  ^ table
      [ "Project agreement"; "Accepted value" ]
      [
        [ "Source history root"; code (value "source" project) ];
        [ "Selected instruction tree"; code (value "bundle" project) ];
        [ "Completion policy"; e "finish_policy" project ];
        [ "Maximum active cards"; e "max_active_cards" project ];
      ]
  ^ "<p>Read the complete registered instructions with <code>bb instructions export "
  ^ e "id" project
  ^ " &lt;new-directory&gt;</code>. This exports the immutable bundle, not local edits to it.</p>"
  ^ "<h4>Registered instruction files</h4>" ^ instructions project ^ "<h4>Active agreements</h4>"
  ^ Board_paging.table ~label:"Active agreements"
      [ "Card"; "Attempt"; "Pinned bundle"; "Pinned policy" ]
      (List.map
         (fun c ->
           let h = get "holding" c in
           (search c, [ e "id" c; code (value "attempt" h); code (value "bundle" h); e "policy" h ]))
         pins)
  ^ "<aside>Git stores and transports the board. The client validates transitions and publishes a \
     guarded commit. Source edits and delivery use ordinary Git. No worktree or server is \
     required.</aside>"

let recovery cards =
  let relevant =
    List.filter (fun c -> get "checkpoint" c <> `Null || value "status" c = "waiting") cards
  in
  "<div class=flow><span>Explicit scratch</span><b>→</b><span>Hand back<br><small>Checkpoint + \
   release</small></span><b>→</b><span>Claim again</span><b>→</b><span>Restore<br><small>New \
   private directory</small></span></div>"
  ^ Board_paging.table ~label:"Recovery"
      [ "Card"; "State"; "Holder"; "Checkpoint tree"; "Context" ]
      (List.map
         (fun c ->
           ( search c,
             [
               e "id" c;
               e "status" c;
               escape (holder c);
               (if get "checkpoint" c = `Null then "No checkpoint" else code (value "checkpoint" c));
               e "reason" c;
             ] ))
         relevant)
  ^ "<aside>Wait retains claims. Hand-back captures only the supplied scratch directory plus the \
     source HEAD base, reopens the card and releases resources. Restore refuses an existing \
     destination. Unique scratch is never automatically cleaned up.</aside>"
