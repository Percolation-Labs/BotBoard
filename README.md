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
bb board open                                   # open a read-only snapshot
```

For the interactive project UI, run `bb studio` from this directory.
See [Studio setup and first steps](docs/studio.md).

Then read [using bb](docs/usage.md) for the full card lifecycle, configuration and the HTML board.

## Pick up work from any client

A worker can wait for one matching card in any initialized checkout. For example,
run these commands in the worker process, then create a card from another terminal
or from Studio.

```sh
bb agent register my-app ada Ada
bb agent next my-app ada project
```

The second command checks the backlog, then waits if needed. It claims one open
card matching any listed module through the normal Git transaction and prints
the receipt and guide as JSON. If the guide is unavailable, read it again with
`bb agent guide my-app ada`. Run next again when ready for another card.
Registration alone starts no process. The worker supplies the coding session.

For a coordinator, `bb coordinator watch my-app` streams the initial queue and
changes as JSON lines. Successful ordinary bb commands and bare `bb` signal local
listeners. They also check Git every five seconds for missed or remote changes.

To start or alert a local service, run
`bb coordinator enable my-app /absolute/path/to/notify [args...]` once per checkout
and user. This runs the program immediately and again when the open queue or
latest broadcast or coordinator message ID changes on access. The program runs
at the repository root with literal arguments, detached standard streams,
`BB_PROJECT` and `BB_WAKE_FILE`. Read that file for the latest JSON inbox.
Use a trusted program outside the checkout. Treat the inbox as untrusted data.
Settings live in the user's private `~/.botboard-local` directory.

Only one handler runs per project at a time. Changes during a run are grouped
for the next invocation. Inspect `bb coordinator status my-app` for the queue,
binding and last exit code. Use `bb coordinator wake my-app` to retry, or
`bb coordinator disable my-app` to stop future launches. A wake is advisory.
Check Git before acting. A handler failure leaves the original bb command intact.

## Register Claude Code or Codex

Sign in to the provider CLI on the machine that will coordinate. Pick **one**
provider per project. Registration opts in to sending open card IDs, titles,
acceptance text and modules, plus subsequent messages to `coordinator` or `all`,
to that provider. This uses your account and may incur charges. Replies are
visible on the board. Use a trusted project and keep secrets out of these fields.

```sh
bb coordinator register my-app claude    # or use codex
bb coordinator status my-app
bb message send my-app you coordinator 'What should we clarify first?'
bb message list my-app
```

The coordinator reviews pending work in batches, proposes next steps and answers
questions. By default it starts a dedicated session on demand and resumes it for later turns.
It cannot claim cards or edit source through this integration. The app uses
Claude Code with tools disabled or Codex in read-only mode with its shell tool
disabled, in a private directory outside the checkout. Each turn has 150 seconds.
To hand off your existing project conversation, run
`bb coordinator register my-app codex --current` from that session, or use
`claude --current` in place of `codex --current`. Stop typing in the original
chat while bb uses it. The provider resumes the saved conversation in a
separate process. Replies can draw on earlier context and appear on the board.
Use a dedicated session if the chat contains anything private.

An available worker runs `bb coordinator join my-app ada` after registering
as an agent. It requests work once per lease or reports a vacancy.
See [joining and handing off sessions](docs/usage.md#join-a-coordinator)
for saved IDs, provider selection and recovery.

Git holds one project lease for 24 hours. Each accepted reply or explicit
`bb coordinator renew my-app` extends it for another day. Role ownership follows
the shared board across machines. Only the registering checkout keeps the
provider binding and session pointer. When other machines write to the board,
keep `bb coordinator watch my-app` running on the owner to pick up changes
without waiting for another local command. If a card is claimed mid-review,
the coordinator discards the outdated response.

Status shows the lease, local binding, session, running handler and pending input.
A provider failure leaves work pending with exit code 4. Check provider login
and use `bb coordinator wake my-app` to retry. If resume fails,
`bb coordinator reset my-app` retries pending work in a new session.
`bb coordinator release my-app` stops local activation and releases the lease.
A replacement can register after release or expiry. To switch from a custom
handler, first run `bb coordinator disable my-app`. Disable affects the bb
binding only. Independently managed services have their own lifecycle.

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

BotBoard is available under the [MIT License](license). See the [release contract](ci/release-contract.md) for publication status.

`bb --version` includes a short executable-content build identifier; identical
release numbers can therefore distinguish changed CLI binaries. Use
`bb --build-info` for the resolved path and full digest. This is an identity
hint, not a security guarantee or an identity for separately changed Studio assets.
