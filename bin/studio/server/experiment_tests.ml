open Experiment_types

let contains_any text needles =
  List.exists (fun n -> Experiment_history.contains text n) needles

let mock_markers =
  [ "unittest.mock"; "magicmock"; "monkeypatch"; "patch("; "assert_called";
    "jest.fn"; "vi.fn"; "mockall"; "sinon."; "create_autospec" ]

let shape_markers =
  [ "isinstance("; "hasattr("; "typeof "; "tohaveproperty"; "assertisinstance";
    "assertisnotnone"; "assertisnone" ]

let assert_markers =
  [ "assert"; "expect("; "alcotest."; "check "; "failwith"; "should_panic";
    "raises("; "assertraises"; "equal"; "fail(" ]

let snapshot_markers =
  [ "tomatchsnapshot"; "tomatchinlinesnapshot"; "assert_snapshot!"; "insta::"; "uv_snapshot!" ]

let volatile_markers =
  [ "@pytest.mark.skip"; "@unittest.skip"; "#[ignore]"; "test.skip("; "it.skip("; "xfail" ]

let error_markers =
  [ "assertraises"; "pytest.raises"; "should_panic"; "tothrow"; "result.error";
    "err("; "invalid"; "reject"; "timeout"; "corrupt"; "forbid"; "error(";
    "except "; "400"; "403"; "404"; "500"; "refuse"; "fail" ]

let relation_markers =
  [ "hypothesis"; "@given"; "qcheck"; "proptest"; "quickcheck"; "roundtrip";
    "round_trip"; "idempoten"; "commut"; "invariant"; "monoton"; "property" ]

let concurrency_markers =
  [ "threading"; "asyncio"; "lwt.both"; "concurrent"; "restart"; "crash";
    "recover"; "partition"; "stale"; "lease"; "race"; "parallel"; "fault" ]

type case_class =
  | Wiring_mock
  | Shape_only
  | Echo_trivial
  | Assertionless
  | Snapshot
  | Volatile_skipped
  | Behavioral

let is_case_start ext line =
  let t = String.trim line in
  if ext = ".py" then String.starts_with ~prefix:"def test_" t || String.starts_with ~prefix:"async def test_" t
  else if ext = ".ml" then
    String.starts_with ~prefix:"let test_" t || Experiment_history.contains t "test_case "
  else if ext = ".rs" then t = "#[test]" || String.starts_with ~prefix:"#[tokio::test" t
  else if ext = ".go" then String.starts_with ~prefix:"func Test" t
  else
    String.starts_with ~prefix:"test(" t || String.starts_with ~prefix:"it(" t
    || String.starts_with ~prefix:"test.skip(" t || String.starts_with ~prefix:"it.skip(" t

let extract_cases path text =
  let ext = Filename.extension path |> String.lowercase_ascii in
  let lines = String.split_on_char '\n' text in
  let cases = ref [] and cur = ref [] and active = ref false in
  let flush () =
    if !active && !cur <> [] then cases := List.rev !cur :: !cases;
    cur := []
  in
  List.iter
    (fun line ->
      if is_case_start ext line then (
        flush ();
        active := true;
        cur := [ line ])
      else if !active then cur := line :: !cur)
    lines;
  flush ();
  if !cases = [] then [ lines ] else List.rev !cases

let classify_case lines =
  let body = String.concat "\n" lines |> String.lowercase_ascii in
  let body_only =
    match lines with _ :: rest when rest <> [] -> String.concat "\n" rest |> String.lowercase_ascii | _ -> body
  in
  let non_empty =
    List.filter (fun l -> let s = String.trim l in s <> "" && not (String.starts_with ~prefix:"#" s) && not (String.starts_with ~prefix:"//" s)) lines
  in
  let has_assert = contains_any body_only assert_markers in
  let has_error = contains_any body error_markers in
  let has_rel = contains_any body relation_markers in
  let has_conc = contains_any body concurrency_markers in
  let cls =
    if contains_any body volatile_markers then Volatile_skipped
    else if contains_any body snapshot_markers then Snapshot
    else if contains_any body mock_markers then Wiring_mock
    else if not has_assert then Assertionless
    else if contains_any body shape_markers && not has_error && not has_rel && List.length non_empty <= 8 then
      Shape_only
    else if List.length non_empty <= 4 && not has_error && not has_rel && not has_conc then
      Echo_trivial
    else Behavioral
  in
  (cls, has_error, has_rel, has_conc)

let is_fix_commit s =
  let l = String.lowercase_ascii s in
  List.exists (fun p -> String.starts_with ~prefix:p l) [ "fix"; "revert"; "bugfix"; "hotfix" ]

let report ~root ~paths ~usable =
  let test_files = List.filter Experiment_imports.is_test_file paths |> List.take 1500 in
  let touches = Hashtbl.create 256 and fix_touches = Hashtbl.create 256 in
  List.iter
    (fun c ->
      let fix = is_fix_commit c.subject in
      List.iter
        (fun f ->
          if Experiment_imports.is_test_file f then (
            Hashtbl.replace touches f (1 + Option.value ~default:0 (Hashtbl.find_opt touches f));
            if fix then Hashtbl.replace fix_touches f (1 + Option.value ~default:0 (Hashtbl.find_opt fix_touches f))))
        (List.sort_uniq String.compare c.files))
    usable;
  let total_cases = ref 0 and wiring = ref 0 and shape = ref 0 and echo = ref 0 in
  let assertless = ref 0 and snap = ref 0 and volatile = ref 0 and behav = ref 0 in
  let err_n = ref 0 and rel_n = ref 0 and conc_n = ref 0 in
  let file_rows = ref [] in
  List.iter
    (fun path ->
      match Experiment_imports.read_capped (Filename.concat root path) with
      | None -> ()
      | Some text ->
          let cases = extract_cases path text in
          let f_tot = List.length cases and f_red = ref 0 and f_err = ref 0 and f_rel = ref 0 and f_conc = ref 0 in
          List.iter
            (fun lines ->
              incr total_cases;
              let cls, he, hr, hc = classify_case lines in
              (match cls with
              | Wiring_mock -> incr wiring; incr f_red
              | Shape_only -> incr shape; incr f_red
              | Echo_trivial -> incr echo; incr f_red
              | Assertionless -> incr assertless; incr f_red
              | Snapshot -> incr snap; incr f_red
              | Volatile_skipped -> incr volatile
              | Behavioral -> incr behav);
              if he then (incr err_n; incr f_err);
              if hr then (incr rel_n; incr f_rel);
              if hc then (incr conc_n; incr f_conc))
            cases;
          let t = Option.value ~default:0 (Hashtbl.find_opt touches path) in
          let fx = Option.value ~default:0 (Hashtbl.find_opt fix_touches path) in
          let churn_ratio = if t = 0 then 0.0 else float (t - fx) /. float t in
          let red_frac = float !f_red /. float (max 1 f_tot) in
          file_rows := (path, f_tot, !f_red, red_frac, t, fx, churn_ratio, !f_err, !f_rel, !f_conc) :: !file_rows)
    test_files;
  let redundant_total = !wiring + !shape + !echo + !assertless + !snap in
  let denom = float (max 1 !total_cases) in
  let candidates =
    !file_rows
    |> List.filter (fun (_, _, r, _, t, fx, _, _, _, _) -> r > 0 || (t >= 3 && fx = 0))
    |> List.sort (fun (_, _, ra, rfa, ta, fxa, _, _, _, _) (_, _, rb, rfb, tb, fxb, _, _, _, _) ->
           let sa = (rfa *. 10.0) +. float ra +. (if fxa = 0 then float ta else 0.0) in
           let sb = (rfb *. 10.0) +. float rb +. (if fxb = 0 then float tb else 0.0) in
           Float.compare sb sa)
    |> List.take 12
    |> List.map (fun (p, tot, red, rfrac, t, fx, cr, er, rl, cn) ->
           `Assoc
             [
               ("path", `String p);
               ("cases", `Int tot);
               ("redundant_candidates", `Int red);
               ("redundant_fraction", `Float rfrac);
               ("git_touches", `Int t);
               ("bugfix_touches", `Int fx);
               ("refactor_churn_ratio", `Float cr);
               ("error_path_cases", `Int er);
               ("relation_cases", `Int rl);
               ("concurrency_cases", `Int cn);
             ])
  in
  `Assoc
    [
      ("test_files_scanned", `Int (List.length !file_rows));
      ("test_cases_scanned", `Int !total_cases);
      ("redundant_candidate_cases", `Int redundant_total);
      ("redundant_candidate_fraction", `Float (float redundant_total /. denom));
      ( "classes",
        `Assoc
          [
            ("wiring_mock", `Int !wiring);
            ("shape_only", `Int !shape);
            ("echo_trivial", `Int !echo);
            ("assertionless", `Int !assertless);
            ("snapshot", `Int !snap);
            ("volatile_skipped", `Int !volatile);
            ("behavioral", `Int !behav);
          ] );
      ( "missing_guard_coverage",
        `Assoc
          [
            ("error_path_cases", `Int !err_n);
            ("error_path_fraction", `Float (float !err_n /. denom));
            ("relation_property_cases", `Int !rel_n);
            ("relation_property_fraction", `Float (float !rel_n /. denom));
            ("concurrency_lifecycle_cases", `Int !conc_n);
            ("concurrency_lifecycle_fraction", `Float (float !conc_n /. denom));
          ] );
      ("top_pruning_candidates", `List candidates);
    ]
