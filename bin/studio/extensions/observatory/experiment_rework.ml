open Lwt.Syntax

type hunk = {
  file : string;
  old_start : int;
  old_end : int;
  new_start : int;
  new_end : int;
}

type diff_commit = {
  sha : string;
  timestamp : int;
  hunks : hunk list;
}

let parse_range part =
  match String.split_on_char ',' part with
  | [ s ] ->
      let start = Option.value ~default:0 (int_of_string_opt s) in
      (start, start)
  | [ s; l ] ->
      let start = Option.value ~default:0 (int_of_string_opt s) in
      let len = Option.value ~default:1 (int_of_string_opt l) in
      (start, start + max 0 (len - 1))
  | _ -> (0, 0)

let parse_hunk_header file line =
  match String.split_on_char ' ' line with
  | "@@" :: old_p :: new_p :: _ when String.length old_p > 1 && String.length new_p > 1 ->
      let old_s, old_e = parse_range (String.sub old_p 1 (String.length old_p - 1)) in
      let new_s, new_e = parse_range (String.sub new_p 1 (String.length new_p - 1)) in
      Some { file; old_start = old_s; old_end = old_e; new_start = new_s; new_end = new_e }
  | _ -> None

let parse_diff raw =
  let lines = String.split_on_char '\n' raw in
  let commits = ref [] in
  let cur_sha = ref "" and cur_ts = ref 0 and cur_file = ref "" and cur_hunks = ref [] in
  let in_header = ref false in
  let flush () =
    if !cur_sha <> "" then
      commits := { sha = !cur_sha; timestamp = !cur_ts; hunks = List.rev !cur_hunks } :: !commits
  in
  List.iter
    (fun line ->
      if String.starts_with ~prefix:"@@@COMMIT " line then (
        flush ();
        in_header := false;
        let rest = String.sub line 10 (String.length line - 10) in
        match String.split_on_char ' ' rest with
        | sha :: ts_s :: _ ->
            cur_sha := sha;
            cur_ts := Option.value ~default:0 (int_of_string_opt ts_s);
            cur_file := "";
            cur_hunks := []
        | _ -> cur_sha := "")
      else if String.starts_with ~prefix:"diff --git " line then (
        cur_file := "";
        in_header := true)
      else if !in_header && String.starts_with ~prefix:"+++ /dev/null" line then
        cur_file := ""
      else if !in_header && String.starts_with ~prefix:"+++ b/" line then
        let path = String.sub line 6 (String.length line - 6) in
        cur_file := if Experiment_history.file_path path then path else ""
      else if String.starts_with ~prefix:"@@ " line then (
        in_header := false;
        if !cur_file <> "" then
          Option.iter (fun h -> cur_hunks := h :: !cur_hunks) (parse_hunk_header !cur_file line)))
    lines;
  flush ();
  !commits

let overlaps a1 a2 b1 b2 = a1 <= b2 + 2 && b1 <= a2 + 2

let median_float xs =
  let arr = Array.of_list xs in
  let n = Array.length arr in
  if n = 0 then 0.0
  else (
    Array.sort Float.compare arr;
    if n mod 2 = 1 then arr.(n / 2) else 0.5 *. (arr.((n / 2) - 1) +. arr.(n / 2)))

let compute ~classify ~file_sizes commits =
  let arr = Array.of_list commits in
  let n = Array.length arr in
  let total_hunks = ref 0 and reworked = ref 0 in
  let local_tot = ref 0 and local_rew = ref 0 in
  let cross_tot = ref 0 and cross_rew = ref 0 in
  let cap_tot = ref 0 and cap_rew = ref 0 in
  let over_tot = ref 0 and over_rew = ref 0 in
  let surv_commits = ref [] and surv_hours = ref [] in
  let file_rew = Hashtbl.create 256 and file_tot = Hashtbl.create 256 in
  for i = 0 to n - 2 do
    let c = arr.(i) in
    let c_files = List.map (fun h -> h.file) c.hunks |> List.sort_uniq String.compare in
    let c_groups = List.filter_map classify c_files |> List.sort_uniq String.compare in
    let is_local = List.length c_groups = 1 in
    let is_cross = List.length c_groups >= 2 in
    let limit = min (n - 1) (i + 20) in
    List.iter
      (fun h ->
        incr total_hunks;
        Hashtbl.replace file_tot h.file (1 + Option.value ~default:0 (Hashtbl.find_opt file_tot h.file));
        if is_local then incr local_tot else if is_cross then incr cross_tot;
        let loc, _ = Option.value ~default:(0, 0) (Hashtbl.find_opt file_sizes h.file) in
        let is_code = not (Experiment_imports.is_manifest_file h.file) in
        let oversized = loc > 300 in
        if is_code && loc > 0 then (if oversized then incr over_tot else incr cap_tot);
        let rec find_hit j =
          if j > limit then None
          else
            let next = arr.(j) in
            let hit =
              List.exists
                (fun nh -> nh.file = h.file && overlaps h.new_start h.new_end nh.old_start nh.old_end)
                next.hunks
            in
            if hit then Some (j - i, max 0 (next.timestamp - c.timestamp))
            else find_hit (j + 1)
        in
        match find_hit (i + 1) with
        | None -> ()
        | Some (dc, dt) ->
            incr reworked;
            Hashtbl.replace file_rew h.file (1 + Option.value ~default:0 (Hashtbl.find_opt file_rew h.file));
            if is_local then incr local_rew else if is_cross then incr cross_rew;
            if is_code && loc > 0 then (if oversized then incr over_rew else incr cap_rew);
            surv_commits := float dc :: !surv_commits;
            surv_hours := (float dt /. 3600.0) :: !surv_hours)
      c.hunks
  done;
  let rate a b = if b = 0 then 0.0 else float a /. float b in
  let hotspots =
    Hashtbl.fold
      (fun f r acc ->
        let t = Option.value ~default:1 (Hashtbl.find_opt file_tot f) in
        if r >= 2 then (f, r, t, rate r t) :: acc else acc)
      file_rew []
    |> List.sort (fun (_, ra, _, _) (_, rb, _, _) -> compare rb ra)
    |> List.take 8
    |> List.map (fun (f, r, t, frac) ->
           `Assoc
             [
               ("path", `String f);
               ("reworked_hunks", `Int r);
               ("total_hunks", `Int t);
               ("rework_fraction", `Float frac);
             ])
  in
  `Assoc
    [
      ("window_commits", `Int n);
      ("horizon_commits", `Int 20);
      ("hunks_evaluated", `Int !total_hunks);
      ("hunks_reworked", `Int !reworked);
      ("overall_rework_rate", `Float (rate !reworked !total_hunks));
      ("local_commit_hunks", `Int !local_tot);
      ("local_commit_rework_rate", `Float (rate !local_rew !local_tot));
      ("cross_boundary_commit_hunks", `Int !cross_tot);
      ("cross_boundary_rework_rate", `Float (rate !cross_rew !cross_tot));
      ("capped_file_hunks", `Int !cap_tot);
      ("capped_file_rework_rate", `Float (rate !cap_rew !cap_tot));
      ("oversized_file_hunks", `Int !over_tot);
      ("oversized_file_rework_rate", `Float (rate !over_rew !over_tot));
      ("median_survival_commits", `Float (median_float !surv_commits));
      ("median_survival_hours", `Float (median_float !surv_hours));
      ("top_rework_files", `List hotspots);
    ]

let analyze ~root ~revision ~classify ~file_sizes =
  let args =
    [
      "git"; "-c"; "core.quotepath=false"; "log"; "--first-parent"; "--no-renames";
      "--no-textconv"; "--no-ext-diff"; "--no-color"; "-n"; "400";
      "--format=@@@COMMIT %H %at"; "-U0"; "--end-of-options"; revision;
    ]
  in
  Lwt.catch
    (fun () ->
      Lwt_process.with_process_in ~timeout:60. ~cwd:root ~stdin:`Dev_null ~stderr:`Dev_null
        ("git", Array.of_list args) (fun proc ->
          let buf = Buffer.create 65536 in
          let truncated = ref false in
          let rec read () =
            let* chunk = Lwt_io.read ~count:16384 proc#stdout in
            if chunk = "" then Lwt.return_unit
            else if Buffer.length buf + String.length chunk > 67_108_864 then (
              truncated := true;
              proc#terminate;
              Lwt.return_unit)
            else (Buffer.add_string buf chunk; read ())
          in
          let* () = read () in
          let+ status = proc#status in
          match status with
          | Unix.WEXITED 0 -> compute ~classify ~file_sizes (parse_diff (Buffer.contents buf))
          | _ when !truncated -> compute ~classify ~file_sizes (parse_diff (Buffer.contents buf))
          | _ -> compute ~classify ~file_sizes []))
    (fun _ -> Lwt.return (compute ~classify ~file_sizes []))
