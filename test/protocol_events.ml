open Botboard

let project : Domain.project =
  {
    id = "demo";
    source = String.make 40 'a';
    bundle = String.make 40 'b';
    modules = [ ("app", [ "main.ml" ]) ];
    policy = Domain.Verified;
    cap = 2;
    lease = None;
  }

let actor : Action.actor = { project = "demo"; card = "one"; agent = "ada" }
let holder : Action.holder = { actor; attempt = "attempt" }

let card : Action.new_card =
  { project = "demo"; card = "two"; title = "Two"; acceptance = "done"; modules = [ "app" ] }

let check action expected =
  let actual = Action.event_kind action |> Action.event_name in
  assert (actual = expected)

let () =
  check (Action.Project project) "project.registered";
  check (Action.Configure project) "project.configured";
  check (Action.Configure_purge (project, [ "old.ml" ])) "project.configured";
  check
    (Action.Agent { project = "demo"; id = "ada"; name = "Ada"; model = Some "test" })
    "agent.registered";
  check (Action.Create card) "card.created";
  check (Action.Claim (actor, None)) "card.claimed";
  check (Action.Work { holder; change = Action.Wait "reason" }) "card.waited";
  check (Action.Work { holder; change = Action.Resume }) "card.resumed";
  check (Action.Work { holder; change = Action.Renew }) "lease.renewed";
  check (Action.Work { holder; change = Action.Checkpoint "scratch" }) "checkpoint.created";
  check (Action.Work { holder; change = Action.Finish (String.make 40 'c') }) "card.finished";
  check (Action.Acquire { holder; kind = Domain.File; name = "main.ml" }) "resource.acquired";
  check (Action.Acquire_files (holder, [ "main.ml" ])) "resource.acquired";
  check
    (Action.Evidence
       { holder; commit = String.make 40 'c'; check = "unit"; outcome = Domain.Passed })
    "check.recorded";
  check (Action.Reopen (actor, String.make 40 'c', "fix")) "card.reopened";
  check
    (Action.Correct_evidence ("demo", "ada", "receipt", Domain.Failed, "bad result"))
    "evidence.corrected";
  check (Action.Coordinate ("demo", Role.Register "codex")) "coordinator.changed";
  check
    (Action.Message { project = "demo"; actor = "ada"; target = "all"; text = "hello" })
    "message.sent"
