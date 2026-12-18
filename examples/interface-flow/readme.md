# Concurrent interface negotiation

Three scripted actors negotiate one shared JSON interface through real bb commands. The runner checks concurrent requests, a combined projection, consumer adoption and publication.

## Run it

Run against a built or installed bb:

```sh
python3 examples/interface-flow/run.py /absolute/path/to/bb
```

That creates and removes only its own temporary Git repository. To retain a playable board and report, pass a new directory:

```sh
python3 examples/interface-flow/run.py /absolute/path/to/bb /tmp/bb-interface-example
open /tmp/bb-interface-example/board.html
```

## The actors

The three actors are scripted, not model agents.

| Actor | Role |
| --- | --- |
| `holder` | Holds the utility contract. |
| `alice` | Requests pagination. |
| `bob` | Requests stable sorting. |

## What happens

1. They send concurrently. A losing board CAS is retried only after re-reading and verifying the still-current holder.
2. The holder combines the requests into one checkpointed projection while retaining its provider claim.
3. Both consumers restore and verify exact projected bytes in private scratch.
4. The holder then publishes the actual interface with ordinary Git.
5. Consumers verify that actual committed contract before recording evidence and finishing.

## Delegated helper work (DELEGATE-1)

DELEGATE-1 also gives Alice a second role.

1. While her consumer card remains active she reads an addressed assignment, checks the holder and projection, claims a separate helper card and prepares required.json.
2. The runner checks that neither the interface file nor the contract can be claimed by the helper.
3. The holder compares her committed fixture with the published contract and links the review to her result.
4. Both consumers confirm actual publication before the holder finishes.

Seven cards close and no resources remain held.

## What it proves

The interface is deliberately a small JSON contract, not an implementation of pagination or sorting.

- **Proved:** the observed checks prove checkpoint identity, required declarations, preservation of the existing contract and matching published bytes.
- **Not proved:** they do not prove runtime semantics or language typing.

Language-specific checking requirements live in the shipped editable policy, not in this runner.

The example also observes refusal of a competing contract acquisition.

## What it leaves behind

- Proposal and projection cards remain reachable after completion.
- Private scratch stays in the retained example's `.git/flow-scratch` for inspection.
- No worktrees, branches or persistent services are created.
- The retained output includes `report.json` and a standalone `board.html`.

## Further reading

Read [the pattern](protocol.md) and [the shipped agent procedure](../../defaults/bundle/interface-workflow.md) for stale bases, supersession, holder handoff, disconnection and the boundary between working conventions and actual client enforcement.

The runner itself has annotated boundaries and was checked with `mypy --strict examples/interface-flow/run.py`. That static check concerns the orchestration script; it is separate from proving a real provider implements a projected API.
