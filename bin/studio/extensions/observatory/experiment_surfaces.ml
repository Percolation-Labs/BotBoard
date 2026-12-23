let modularity edges label_of =
  let deg = Hashtbl.create 256 in
  let total_w = ref 0.0 in
  List.iter
    (fun ((a, b), w) ->
      let fw = float w in
      total_w := !total_w +. fw;
      Hashtbl.replace deg a (fw +. Option.value ~default:0.0 (Hashtbl.find_opt deg a));
      Hashtbl.replace deg b (fw +. Option.value ~default:0.0 (Hashtbl.find_opt deg b)))
    edges;
  let two_m = 2.0 *. !total_w in
  if two_m <= 0.0 then 0.0
  else
    let comm_in = Hashtbl.create 64 in
    let comm_tot = Hashtbl.create 64 in
    Hashtbl.iter
      (fun node d ->
        match label_of node with
        | Some c ->
            Hashtbl.replace comm_tot c (d +. Option.value ~default:0.0 (Hashtbl.find_opt comm_tot c))
        | None -> ())
      deg;
    List.iter
      (fun ((a, b), w) ->
        match (label_of a, label_of b) with
        | Some ca, Some cb when ca = cb ->
            let fw = 2.0 *. float w in
            Hashtbl.replace comm_in ca (fw +. Option.value ~default:0.0 (Hashtbl.find_opt comm_in ca))
        | _ -> ())
      edges;
    Hashtbl.fold
      (fun c tot acc ->
        let inside = Option.value ~default:0.0 (Hashtbl.find_opt comm_in c) in
        let frac = tot /. two_m in
        acc +. (inside /. two_m) -. (frac *. frac))
      comm_tot 0.0

let label_propagation edges =
  let adj = Hashtbl.create 256 in
  let add u v w =
    let cur = Option.value ~default:[] (Hashtbl.find_opt adj u) in
    Hashtbl.replace adj u ((v, w) :: cur)
  in
  List.iter (fun ((a, b), w) -> add a b w; add b a w) edges;
  let nodes = Hashtbl.fold (fun k _ acc -> k :: acc) adj [] |> List.sort String.compare in
  let labels = Hashtbl.create (max 16 (List.length nodes)) in
  List.iteri (fun idx node -> Hashtbl.replace labels node idx) nodes;
  let rec iterate step =
    if step >= 30 then ()
    else
      let changed = ref false in
      List.iter
        (fun node ->
          let scores = Hashtbl.create 16 in
          List.iter
            (fun (nbr, w) ->
              let lbl = Hashtbl.find labels nbr in
              Hashtbl.replace scores lbl (w + Option.value ~default:0 (Hashtbl.find_opt scores lbl)))
            (Option.value ~default:[] (Hashtbl.find_opt adj node));
          let cur_lbl = Hashtbl.find labels node in
          let best_lbl, _ =
            Hashtbl.fold
              (fun lbl sc (bl, bs) ->
                if sc > bs || (sc = bs && lbl < bl) then (lbl, sc) else (bl, bs))
              scores (cur_lbl, -1)
          in
          if best_lbl <> cur_lbl then (
            Hashtbl.replace labels node best_lbl;
            changed := true))
        nodes;
      if !changed then iterate (step + 1)
  in
  iterate 0;
  (nodes, labels)

let report ~classify ~all_pairs =
  let strong = List.filter (fun (_, n) -> n >= 3) all_pairs in
  let edges =
    if List.length strong >= 5 then strong
    else List.filter (fun (_, n) -> n >= 2) all_pairs
  in
  let nodes, labels = label_propagation edges in
  let clusters = Hashtbl.create 64 in
  List.iter
    (fun node ->
      let lbl = Hashtbl.find labels node in
      let cur = Option.value ~default:[] (Hashtbl.find_opt clusters lbl) in
      Hashtbl.replace clusters lbl (node :: cur))
    nodes;
  let cluster_list =
    Hashtbl.fold (fun _ files acc -> if List.length files >= 2 then files :: acc else acc) clusters []
    |> List.sort (fun a b -> compare (List.length b) (List.length a))
  in
  let total_classified = ref 0 in
  let total_majority = ref 0 in
  let misaligned = ref [] in
  List.iter
    (fun files ->
      let gcounts = Hashtbl.create 8 in
      let classified_n = ref 0 in
      List.iter
        (fun f ->
          match classify f with
          | Some g ->
              incr classified_n;
              Hashtbl.replace gcounts g (1 + Option.value ~default:0 (Hashtbl.find_opt gcounts g))
          | None -> ())
        files;
      if !classified_n > 0 then (
        let groups_sorted =
          Hashtbl.fold (fun g c acc -> (g, c) :: acc) gcounts []
          |> List.sort (fun (_, a) (_, b) -> compare b a)
        in
        let top_c = match groups_sorted with (_, c) :: _ -> c | [] -> 0 in
        total_classified := !total_classified + !classified_n;
        total_majority := !total_majority + top_c;
        if List.length groups_sorted >= 2 then
          let purity = float top_c /. float !classified_n in
          misaligned := (List.length files, purity, groups_sorted, List.sort String.compare files) :: !misaligned))
    cluster_list;
  let declared_q = modularity edges classify in
  let latent_q = modularity edges (fun f -> Option.map string_of_int (Hashtbl.find_opt labels f)) in
  let alignment =
    if !total_classified = 0 then 0.0
    else float !total_majority /. float !total_classified
  in
  let misaligned_json =
    !misaligned
    |> List.sort (fun (na, pa, _, _) (nb, pb, _, _) ->
           let c = compare nb na in
           if c <> 0 then c else compare pa pb)
    |> List.take 8
    |> List.map (fun (n, purity, groups, files) ->
           `Assoc
             [
               ("size", `Int n);
               ("purity", `Float purity);
               ( "declared_groups",
                 `List
                   (List.map
                      (fun (g, c) -> `Assoc [ ("group", `String g); ("files", `Int c) ])
                      groups) );
               ("sample_files", `List (List.map (fun f -> `String f) (List.take 8 files)));
             ])
  in
  `Assoc
    [
      ("edges_used", `Int (List.length edges));
      ("clustered_files", `Int (List.length nodes));
      ("latent_cluster_count", `Int (List.length cluster_list));
      ("boundary_alignment_purity", `Float alignment);
      ("declared_modularity", `Float declared_q);
      ("latent_modularity", `Float latent_q);
      ("modularity_gap", `Float (latent_q -. declared_q));
      ("misaligned_cluster_count", `Int (List.length !misaligned));
      ("misaligned_clusters", `List misaligned_json);
    ]
