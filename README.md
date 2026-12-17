# BotBoard

BotBoard is a Git-backed board protocol with a small OCaml client. It lets people and agents name work, describe its surface, claim responsibility, record evidence and hand work over through inspectable Git state.

This repository is a shell, not a functioning board client. Only `--help` and `--version` run. The protocol is a draft to implement and test; no registration, messaging, lease, checkpoint or publication operations exist yet.

## The system

```text
people and agents
       │
   OCaml client ─── local workspace and private scratch
       │
   Git objects + board ref
       │ fetch / guarded push
   shared Git remote
```

There is no required coordinator server, database, agent runtime or message broker. Git stores and transports records. The protocol defines valid transitions. The client checks them. A shared remote accepts distributed updates; each workspace retains its own filesystem.

Start with [A protocol we can inspect. A system we can test.](protocol/README.md).

Open [the interactive protocol guide](PROTOCOL.html) for system and stage diagrams, surfaces, bundle registration and recovery. It is self-contained and works directly from disk:

```sh
open PROTOCOL.html
```

## Protocol versus working protocol

The core protocol defines identities, cards, surfaces, claims, events, evidence, recovery and synchronization. It does not hard-code one team's prompts or workflow preferences.

A project's working protocol is a registered, immutable bundle of settings and skills. The board stores the bundle contents and the project's selected revision. Each claim pins that revision so agents can discover the same rules. Registration is specified in [working protocols](protocol/08-working-protocols.md), not implemented.

The [shared-tree example](examples/bundles/shared-tree/README.md) illustrates our opinionated approach: one shared working tree per workspace, small private scratch spaces, explicit file and contract claims, frequent publication, and exact-content verification. `try` is optional, never a default step or prerequisite. Other teams can supply other bundles without replacing the board protocol.

## Build the shell

Requires OCaml 4.14+ and Dune 3.0+.

With an opam-managed compiler, activate its environment first (`eval "$(opam env)"`).

```sh
dune build
dune exec botboard -- --help
dune exec botboard -- --version
```

Dune generates `botboard.opam` from `dune-project`. There are no external OCaml library dependencies yet. Protocol tests have not been implemented; building the shell does not validate the proposed guarantees.

## Layout

| Directory | Purpose |
| --- | --- |
| `protocol/` | Normative draft, grouped by concern, with invariants and acceptance cases. |
| `lib/protocol/` | Reserved home for pure protocol types and transition decisions. |
| `lib/git/` | Reserved boundary for standard Git commands and publication. |
| `lib/workspace/` | Reserved local scratch, capture and restore boundary. |
| `lib/client/` | Reserved orchestration between those boundaries. |
| `bin/` | CLI shell; no protocol logic. |
| `examples/bundles/` | Example registered settings and agent skills. |
| `examples/board/` | Illustrative wire records, not live board state. |
| `test/` | Planned conformance cases; no passing claims implied. |

## Implementation boundary

Reuse Git for objects, hashing, trees, commits, refs and transport. Keep protocol decisions pure and separate from processes and filesystems. Make errors typed, publication guarded and retries identifiable. Keep optional execution views out of core state.

Build the smallest vertical slice first: register a project and working-protocol bundle, read them back from another clone, and reject a stale competing registration. Then add claims, evidence and recovery under the same transition model. See [implementation plan](docs/implementation-plan.md).
