let now () =
  match Sys.getenv_opt "BOTBOARD_TEST_NOW" with
  | None | Some "" -> int_of_float (Unix.time ())
  | Some value -> (
      match int_of_string_opt value with
      | Some n when n >= 0 && String.for_all (function '0' .. '9' -> true | _ -> false) value -> n
      | _ -> Fault.invalid "BOTBOARD_TEST_NOW must be decimal Unix seconds")
