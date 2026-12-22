open Domain

let extends_map ~purged old next =
  List.for_all
    (fun (name, paths) ->
      match List.assoc_opt name next with
      | Some files -> List.for_all (fun path -> List.mem path files || List.mem path purged) paths
      | None -> false)
    old

let check_purged (s : Domain.t) (p : project) purged =
  let next_paths = List.concat_map snd p.modules in
  List.iter
    (fun path ->
      Domain.path path;
      if List.mem path next_paths then Fault.conflict ("Cannot purge reassigned file: " ^ path);
      if
        List.exists
          (fun (r : resource) -> r.project = p.id && r.kind = File && r.name = path)
          s.resources
      then Fault.conflict ("Cannot purge held file resource: " ^ path))
    purged

let validate_update ~purged (s : Domain.t) ~(old : project) ~(next : project) =
  if old.source <> next.source then Fault.conflict "Project source identity cannot change";
  if purged <> [] then check_purged s next purged;
  if
    (not (extends_map ~purged old.modules next.modules))
    && List.exists (fun (c : card) -> c.project = next.id && c.holding <> None) s.cards
  then Fault.conflict "Active attempts allow only additive project map changes"
