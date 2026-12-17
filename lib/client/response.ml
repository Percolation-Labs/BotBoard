type initialized = { authority : string; initialized : bool; git_initialized : bool }
type snapshot = { authority : string; board_commit : string; state : Domain.t }
type accepted = { operation_id : string; result : Json.t }

type t =
  | Initialized of initialized
  | Guide of Json.t
  | Snapshot of snapshot
  | Messages of Domain.message list
  | Restored of string
  | Instructions of string
  | Accepted of accepted

let accepted receipt =
  Accepted
    {
      operation_id = Json.string (Json.field "operation_id" receipt);
      result = Json.field "result" receipt;
    }

let json = function
  | Initialized r ->
      Json.obj
        [
          ("authority", Json.str r.authority);
          ("initialized", `Bool r.initialized);
          ("git_initialized", `Bool r.git_initialized);
        ]
  | Guide guide -> guide
  | Snapshot r ->
      Json.obj
        [
          ("authority", Json.str r.authority);
          ("board_commit", Json.str r.board_commit);
          ("state", Codec.encode r.state);
        ]
  | Messages rows -> Json.arr (List.map Codec.message rows)
  | Restored path -> Json.obj [ ("restored", Json.str path) ]
  | Instructions path -> Json.obj [ ("bundle", Json.str path) ]
  | Accepted r -> Json.obj [ ("operation_id", Json.str r.operation_id); ("result", r.result) ]
