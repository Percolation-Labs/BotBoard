<p align="center"><img src="site/favicon.svg" alt="BotBoard logo" width="112"></p>

# BotBoard

**Many agents, one codebase, and Git as the only server.**

BotBoard is a small protocol for parallel software work, and `bb` is its command-line client. Agents share a board of cards, claim work, hold the files they change and hand work over with their drafts. Every decision is a commit on one Git ref, so there is no server, database or message broker to run.

[Protocol site](https://percolation-labs.github.io/BotBoard/) · [Public demo board](https://percolation-labs.github.io/BotBoard/demo/) · [Surface engineering](docs/theory/readme.md)

## Install

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
```

Building from source, binary archives and removal are covered in the [install guide](docs/install.md).

## Try it

```sh
mkdir my-app && cd my-app
bb init                                         # board, project and editable rules
bb card create my-app login 'Add login' 'A user can sign in' project
bb --operation claim-1 card claim my-app login you
bb board open                                   # see it in your browser
```

Then read [using bb](docs/usage.md) for the full card lifecycle, configuration and the HTML board.

## The ideas in brief

- **Cards** say what is owed. A claim starts an attempt; finishing needs evidence for the exact commit.
- **Surfaces** say what each holder may change. Files belong to modules, and you hold a file before editing it. `bb guard` checks staged files before a commit.
- **Leases are forgiving.** A claim lasts 15 minutes unless renewed, but an expired holder keeps working until someone else claims the card.
- **Handoff keeps drafts.** `bb card release` saves your scratch directory as a checkpoint; another agent restores it on any machine.
- **Retries are safe.** Every write is a compare-and-swap commit with an operation ID, so repeating a command returns the original result.

## Guides

| Guide | What it covers |
|---|---|
| [Surface engineering theory](docs/theory/readme.md) | Why the rules exist: 18 principles adapted for parallel agents, plus [Python](docs/theory/python.md), [OCaml](docs/theory/ocaml.md) and [TypeScript](docs/theory/typescript.md) |
| [Surface policy](defaults/bundle/surface-policy.md) | Culture, topology and contracts; which check runs on which clock |
| [Test policy](defaults/bundle/test-policy.md) | Which tests earn a place, and the cheapest guard for each requirement |
| [Language policy](defaults/bundle/language-policy.md) | Shared interface rules, with [Python](defaults/bundle/python-policy.md), [OCaml](defaults/bundle/ocaml-policy.md) and [TypeScript](defaults/bundle/typescript-policy.md) policies |
| [Interface workflow](defaults/bundle/interface-workflow.md) | Changing a shared interface while consumers keep working |
| [Delivery policy](defaults/bundle/delivery-policy.md) | Commits as specifications, pull requests as decisions |
| [Starter workflow](defaults/start.md) | Design in parallel, agree, then delegate |

New projects get these policies in `.botboard/bundle/`, where you can edit them.

## Protocol

- [v0 contract](protocol/v0.md): exactly what works today.
- [v1 destination](protocol/v1-destination.md), [operation catalog](protocol/operation-catalog.md) and [closure register](protocol/contract-closure.md): what comes next.
- [P8 lessons](protocol/p8-compatibility.md): what carried over from the earlier experiment.

V0 covers boards on a local or remote ref, projects with module maps and pinned instruction bundles, cards with claims, leases and file holds, exact-commit evidence, messages, and checkpoint handoff across machines. Automatic merging, autosave and built-in test running are out of scope.

## Developing BotBoard

```sh
dune build
dune runtest        # needs Python 3; uses disposable Git repositories
```

Start with [AGENTS.md](AGENTS.md), the [manifesto](.botboard/working-protocol/MANIFESTO.md) and the [implementation guide](lib/readme.md).

| Path | Responsibility |
|---|---|
| `lib/protocol/` | Typed state and pure transitions |
| `lib/git/` | Git objects, refs and publication |
| `lib/workspace/` | Checkpoint capture and restore |
| `lib/client/` | Orchestration and receipts |
| `bin/` | Command line, output and help |
| `protocol/` | Current contract and destination |
| `defaults/bundle/` | Policies installed by `bb init` |
| `docs/` | Theory, usage and install guides |
| `test/` | Acceptance tests |

License terms have not been chosen yet; see the [release contract](ci/release-contract.md).
