open Board_markup

let join xs = String.concat ", " (List.map escape xs)
let scope c = List.map string (rows "modules" c)

let holder c =
  let h = get "holding" c in
  if h = `Null then "Unheld" else value "agent" h

let surfaces project cards resources =
  let modules = match get "modules" project with `Assoc xs -> xs | _ -> [] in
  let node (name, files) =
    let scoped = List.filter (fun c -> List.mem name (scope c)) cards in
    let paths = List.map string (list files) in
    let held =
      List.filter
        (fun r ->
          if value "kind" r = "contract" then value "name" r = name
          else List.mem (value "name" r) paths)
        resources
    in
    "<article class=surface><h4>" ^ escape name ^ "</h4><div class=connection>owns ↓</div><ul>"
    ^ String.concat "" (List.map (fun path -> "<li>" ^ code path ^ "</li>") paths)
    ^ "</ul>"
    ^ (if paths = [] then "<p class=empty>No files declared.</p>" else "")
    ^ "<p>Permitted cards · "
    ^ (if scoped = [] then "None" else join (List.map (value "id") scoped))
    ^ "</p>" ^ "<p>Held resources · "
    ^ string_of_int (List.length held)
    ^ "</p></article>"
  in
  "<p class=muted>Modules own exact files. Card scope permits work; a resource claim records who \
   holds a file or module contract.</p>" ^ "<div class=surface-map>"
  ^ String.concat "" (List.map node modules)
  ^ "</div><h4>Permitted surface</h4>"
  ^ table [ "Card"; "Modules"; "Holder" ]
      (List.map (fun c -> [ e "id" c; join (scope c); escape (holder c) ]) cards)
  ^ "<h4>Held surface</h4>"
  ^ table
      [ "Kind"; "Resource"; "Card"; "Attempt" ]
      (List.map
         (fun r -> [ e "kind" r; code (value "name" r); e "card" r; code (value "attempt" r) ])
         resources)
  ^ "<aside>Impact surface · Dependency edges and declared interface relationships are not \
     recorded by v0. This schematic shows ownership, not inferred independence. Importing a module \
     grants no write authority.</aside>"

let agents agents cards =
  table
    [ "Agent"; "Name"; "Current responsibility" ]
    (List.map
       (fun a ->
         let held = List.filter (fun c -> value "agent" (get "holding" c) = value "id" a) cards in
         [
           e "id" a;
           e "name" a;
           (if held = [] then "No held cards"
            else
              String.concat "<br>"
                (List.map
                   (fun c ->
                     e "id" c ^ " · " ^ e "status" c ^ "<br>"
                     ^ code (value "attempt" (get "holding" c)))
                   held));
         ])
       agents)
  ^ "<aside>Registered identities are coordination names, not authenticated users or presence \
     signals. Claims remain held until explicit finish or hand-back; v0 has no automatic \
     expiry.</aside>"

let protocol project cards =
  let pins = List.filter (fun c -> get "holding" c <> `Null) cards in
  "<div class=flow aria-label=\"Protocol stages\"><span>Register<br><small>Agree the map and \
   rules</small></span><b>→</b><span>Claim<br><small>Pin an \
   attempt</small></span><b>→</b><span>Work<br><small>Acquire and \
   coordinate</small></span><b>→</b><span>Check<br><small>Name an exact \
   commit</small></span><b>→</b><span>Finish<br><small>Apply pinned policy</small></span></div>"
  ^ table
      [ "Project agreement"; "Accepted value" ]
      [
        [ "Source history root"; code (value "source" project) ];
        [ "Selected instruction tree"; code (value "bundle" project) ];
        [ "Completion policy"; e "finish_policy" project ];
        [ "Maximum active cards"; e "max_active_cards" project ];
      ]
  ^ "<p>Read the registered instructions with <code>bb instructions export " ^ e "id" project
  ^ " &lt;new-directory&gt;</code>. This exports the immutable bundle, not local edits to it.</p>"
  ^ "<h4>Registered instruction files</h4>"
  ^ String.concat ""
      (List.map
         (fun file ->
           "<details><summary>" ^ e "path" file ^ "</summary><pre>" ^ e "content" file
           ^ "</pre></details>")
         (rows "instruction_files" project))
  ^ "<h4>Active agreements</h4>"
  ^ table
      [ "Card"; "Attempt"; "Pinned bundle"; "Pinned policy" ]
      (List.map
         (fun c ->
           let h = get "holding" c in
           [ e "id" c; code (value "attempt" h); code (value "bundle" h); e "policy" h ])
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
  ^ table
      [ "Card"; "State"; "Holder"; "Checkpoint tree"; "Context" ]
      (List.map
         (fun c ->
           [
             e "id" c;
             e "status" c;
             escape (holder c);
             (if get "checkpoint" c = `Null then "No checkpoint" else code (value "checkpoint" c));
             e "reason" c;
           ])
         relevant)
  ^ "<aside>Wait retains claims. Hand-back captures only the supplied scratch directory plus the \
     source HEAD base, reopens the card and releases resources. Restore refuses an existing \
     destination. Unique scratch is never automatically cleaned up.</aside>"
