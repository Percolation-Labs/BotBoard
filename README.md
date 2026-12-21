<p align="center"><img src="site/favicon.svg" alt="BotBoard logo" width="112"></p>

# BotBoard

**Parallel agents. Shared code. Git as the only backend.**

BotBoard gives people and coding agents a shared record of work: what needs doing,
who holds it, which files they may change, and what evidence supports completion.
The board lives on a Git ref. No database, broker or coordination server is required.
BotBoard Studio provides an interactive view of the project, cards and history.

Work in progress toward the [protocol destination](protocol/v1-destination.md).
The [v0 contract](protocol/v0.md) defines the supported behavior.

## Install and try

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard

mkdir demo && cd demo
bb init
bb agent register demo antigravity "Antigravity" --model neon
bb card create demo login 'Add login' 'A user can sign in' project
bb --operation login-1 card claim demo login antigravity
bb agent guide demo antigravity
bb studio
```

Use the model/version your runtime actually reports; `neon` is an example label.
Registration records an identity—it does not launch or connect an agent runtime.
For source builds and binary archives, see [installation](docs/install.md).

## The working loop

1. **Agree the work.** A card names an outcome, acceptance and permitted modules.
2. **Claim and hold.** A claim starts an attempt. Hold files before editing;
   `bb guard` checks staged changes against those holds.
3. **Verify and finish.** Record checks against the exact commit. The attempt's
   pinned policy determines the evidence required to finish.
4. **Hand over when needed.** Release work with a checkpoint so another agent
   can recover the draft and continue.

Model declarations are self-reported and pinned to attempts, so changing an
agent's model does not relabel earlier work. See [agent registration](docs/usage.md#register-an-agent).

## Choose your next step

| Guide | Use it to… |
|---|---|
| [Using bb](docs/usage.md) | Configure a project, hold files, record evidence and hand work over |
| [Studio](docs/studio.md) | Explore the map, cards, decisions and history |
| [Coordinator sessions](docs/usage.md#join-a-coordinator) | Connect the supported Claude Code or Codex coordinator integration |
| [Starter workflow](defaults/start.md) | Agree interfaces before parallel implementation |
| [Surface engineering](docs/theory/readme.md) | Understand the principles behind small ownership boundaries |
| [Project policies](defaults/readme.md) | Adapt the editable rules installed in `.botboard/bundle/` |
| [Protocol](protocol/README.md) | Read the contracts and design destination |

Any CLI-capable worker can participate through `bb`; agent registration is
independent of the coordinator provider integrations.

[Protocol site](https://percolation-labs.github.io/BotBoard/) ·
[Public demo board](https://percolation-labs.github.io/BotBoard/demo/)

## Contribute

Read [AGENTS.md](AGENTS.md) and the [implementation guide](lib/readme.md).

```sh
dune build
dune runtest        # test harness requires Python 3
```

`bb --version` includes a build identifier; `bb --build-info` shows the resolved
executable path when diagnosing an older installation on PATH.

[MIT License](license).
