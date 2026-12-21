# Planning submissions (PLAN-PREFLIGHT-1)

Planning messages are durable project records. Structured commands construct
the same `plan.v1` messages used by replay; they introduce no second planning
database or scheduler.

## Commands

```text
bb plan schematic PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan design PROJECT CARD AGENT ATTEMPT COMMIT REVIEWER...
bb plan proposal PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan agree PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan object PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan open PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan iteration PROJECT CARD AGENT ATTEMPT COMMIT DETAIL
bb plan retract PROJECT AGENT OPERATION REASON
```

`DETAIL` and `REASON` are single nonblank arguments; quote phrases in a shell.
`COMMIT` is resolved to its full source commit ID before submission. Design
accepts reviewer IDs as separate arguments, without prose mixed into the roster.
The actor remains the named agent and the target is always `all`. Existing
operation IDs retain ordinary message receipt semantics.

## One validation boundary

The client validates new planning messages after receipt lookup against the
same accepted board tip and state used for publication. The Git compare-and-swap
still rejects a concurrent board change. An accepted retry returns its original
receipt without reinterpreting it against today's state.

Both `bb plan` and raw `bb message send` messages beginning with `plan.v1` use
this boundary. Ordinary messages remain ordinary messages. The shared planning
rules check phase ordering, source revisions, coordinator identity, registered
and unique reviewer IDs, active reviewer attempts, objections and all required
agreements before opening. Refusal leaves the board unchanged and explains the
violated rule; a structured command is not a bypass or an approval.

The adapter parses and serializes arguments. `Plan_audit.preflight` consumes the
candidate `Action.message`, the accepted parent tip and its `Domain.t` snapshot.
`Plan_history.read_at` reads that exact tip. Historical audit and live preflight
apply the same `Plan_rules`; validators must not diverge between entry points.

## Current cycles and historical failures

Live preflight checks the latest effective, unretracted schematic cycle. It
does not reinterpret earlier completed cycles as current approval. A current
unfinished or invalid cycle requires an explicit correction before dependent
phases can proceed; a new schematic does not silently reset it.

Full `bb board audit` still checks the entire history. A valid new submission
does not repair an old violation, approve previously unreviewed scope, or make
the full audit pass. This separation allows ordinary work under a valid current
agreement while keeping historical defects visible. Retractions remain explicit
records governed by the existing sender and ordering rules.

This is cooperative validation, not identity authentication. The project
manifesto defines review requirements and who may decide exceptions. No new
recovery baseline or waiver is implied by these commands.

## Verification

Exercise a real project through schematic, design, independent agreement and
opening. Wrong revisions, duplicate or unknown reviewers, inactive attempts and
premature opening must refuse without a board write through both entry points.
Accepted retries must retain their receipt. Legacy invalid history fixtures
must remain explicitly distinguishable from newly submitted messages; never
disable preflight to manufacture a passing historical audit.
