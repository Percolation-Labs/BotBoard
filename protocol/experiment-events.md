# Experiment event contract

Clause: EXP-1. This contract defines which BotBoard events are durable and which
Surface Engineering measurements Studio may derive from Git. It is an
experimental measurement surface; it does not change authority, completion or
the accepted board lifecycle.

## Durable board transitions

Every accepted mutation commit stores an event with its operation ID, expected
board commit, observed time and complete canonical request. The request carries
the project, actor, card, attempt and operation-specific inputs. `event_kind`
is a stable summary for readers; the request remains the source of its detail.

| Event kind | Accepted operation |
| --- | --- |
| `project.registered` | Register a project |
| `project.configured` | Change project configuration |
| `agent.registered` | Register or update an agent, including its self-declared model |
| `card.created` | Create a card |
| `card.claimed` | Claim or reclaim a card |
| `card.waited` | Record a reason for waiting |
| `card.resumed` | Resume a waiting card |
| `lease.renewed` | Renew an active claim |
| `checkpoint.created` | Hand back a card with a checkpoint |
| `card.finished` | Finish a card |
| `resource.acquired` | Acquire one or more file/interface resources |
| `check.recorded` | Record check evidence against a source commit |
| `card.reopened` | Reopen a finished card |
| `evidence.corrected` | Correct a prior evidence record |
| `coordinator.changed` | Record a coordinator protocol transition |
| `message.sent` | Publish a durable board message |

Only accepted mutations are board events. Read-only calls, rejected requests,
local Git operations and failed remote publication do not create board commits.
Retried accepted operations resolve to their stored receipt and do not create a
second transition.

CI-BREAK-1 reports are accepted public messages with a `ci.break.v1` body, so
their general event kind remains `message.sent`. Studio also counts the
validated subtype (`rebase_conflict`, `post_rebase_fail`, `main_broken`,
`flaky_check`, `purge_blocked`, `boundary_escape`, or `promise_breach`) as
recorded CI break and escape evidence. `boundary_escape` and `promise_breach`
record defects that escaped local checks or broke a cross-surface promise so
exposure-window and antifragility queries can read them directly from board
history. Each new claim attempt also records its starting source `base_commit`
on the pinned holding when `HEAD` belongs to the registered source history,
making attempt drift directly measurable without reconstructing it from
timestamps. A break report remains an explicit observation, not automatic
detection of the underlying failure.

## Derivable source events

Studio may derive source commits, changed paths, likely bulk changes, candidate
reverts, and declared directory/package/import relationships from Git history.
Derived facts must identify their source commit and heuristic. A commit message
containing “fix” is a label, not proof that a fault was fixed.

## Events the current protocol cannot establish

The board cannot establish rejected guard attempts, rejected pushes, check
duration, hidden shared-tree breakage, a defect escaping the chosen tests, or
human interventions that leave no durable message. A board audit must display
these as unavailable. Studio may record its own explicitly run experiment
observations, separate from the BotBoard event history, but it must not present
them as durable board facts.

## Measurement rules

- Compare the declared map and observed co-change map using a named history
  window, noise rules and minimum support.
- Evaluate a historical prediction only with commits after its cutoff. The
  reported outcome and six-month window must be named.
- Compare against a busy-file baseline and the repository's declared import or
  package graph when that graph can be extracted. Mark a missing baseline as
  unavailable instead of substituting a different measure.
- Show source revision, sample size and exclusions with every result. A result
  is evidence to inspect a boundary, not an automatic verdict to move it.
- A missing event category is a protocol instrumentation gap only when the
  behavior is within BotBoard's authority. Otherwise it remains an external or
  currently unobservable fact.

## Current experiment

The first target is a full-history clone of `astral-sh/uv`. Studio compares
co-changing source files with top-level directory and Cargo package boundaries,
and compares out-of-time co-change prediction with a busy-file baseline and
Cargo manifest dependencies. The same report audits the current project's
durable event kinds and marks protocol gaps. Cloning and analysis are
read-only with respect to the cloned source; Studio does not build or execute
the external repository.

Studio also reports H3 change locality over the training history and the
six-month holdout. It uses source commits as a proxy because ordinary clones
have no BotBoard card-to-commit relation. A commit is local when all selected
files map to one group, crossing when they map to multiple groups, and unmapped
when any selected file has no group. The classified denominator and unmapped
count are shown; this proxy is not a measure of card scope compliance.
