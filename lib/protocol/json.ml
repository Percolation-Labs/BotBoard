type t = Yojson.Basic.t

let obj x = `Assoc x
let str x = `String x
let arr x = `List x
let fields = function `Assoc x -> x | _ -> Fault.invalid "Expected JSON object"
let optional k j = List.assoc_opt k (fields j)
let field k j = match optional k j with Some v -> v | None -> Fault.invalid ("Missing field: " ^ k)
let string = function `String x -> x | _ -> Fault.invalid "Expected string"
let integer = function `Int x -> x | _ -> Fault.invalid "Expected integer"
let list = function `List x -> x | _ -> Fault.invalid "Expected array"

let rec validate = function
  | `Assoc pairs ->
      let names = List.map fst pairs in
      if List.length names <> List.length (List.sort_uniq String.compare names) then
        Fault.invalid "Duplicate JSON field";
      List.iter (fun (_, v) -> validate v) pairs
  | `List xs -> List.iter validate xs
  | _ -> ()

let parse x =
  let value = try Yojson.Basic.from_string x with Yojson.Json_error s -> Fault.invalid s in
  validate value;
  value

let encode x = Yojson.Basic.to_string x
