<p align="center">
  <img src="site/favicon.svg" alt="BotBoard logo" width="96">
</p>

<h1 align="center">BotBoard</h1>

<p align="center">
  <strong>Parallel agents. Shared code. Git as the only backend.</strong>
</p>

<p align="center">
  <a href="https://percolation-labs.github.io/BotBoard/"><strong>Docs</strong></a> ·
  <a href="https://percolation-labs.github.io/BotBoard/demo/">Live Demo</a> ·
  <a href="https://percolation-labs.github.io/BotBoard/book/">Book</a> ·
  <a href="#quickstart">Quickstart</a> ·
  <a href="#the-working-loop">Working Loop</a> ·
  <a href="#guides">Guides</a>
</p>

---

BotBoard gives people and coding agents a shared record of work: what needs
doing, who holds it, which files they may edit, and what evidence supports
completion. The entire board lives on a Git ref — no database, broker, or
coordination server required. **BotBoard Studio** (`bb studio`) provides an
interactive local view of the project map, cards, decisions, and history.

> [!NOTE]
> Work in progress toward the [protocol destination](protocol/v1-destination.md);
> the [v0 contract](protocol/v0.md) defines supported behavior.

## Quickstart

### Install

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
```

*(For source builds and binary archives, see [docs/install.md](docs/install.md).)*

### Run a 60-second board

```sh
mkdir demo && cd demo
bb init
bb agent register demo antigravity "Antigravity" --model neon
bb card create demo login 'Add login' 'A user can sign in' project
bb --operation login-1 card claim demo login antigravity
bb agent guide demo antigravity
bb studio
```

*(Use the model label your runtime actually reports — `neon` is an example.
Registration records an identity; it does not launch or connect an agent
runtime.)*

## The working loop

1. **Agree the work** — A card names an outcome, acceptance criteria, and permitted modules.
2. **Claim and hold** — A claim starts an attempt; hold files before editing and let `bb guard` verify staged changes against those holds.
3. **Verify and finish** — Record checks against the exact commit; the attempt's pinned policy determines required evidence.
4. **Hand over cleanly** — Release work with a checkpoint so another agent can recover the draft and continue.

Model declarations are self-reported and pinned to each attempt, so updating an
agent's model never relabels earlier work ([agent registration](docs/usage.md#register-an-agent)).

## Guides

| Guide | What it covers |
|---|---|
| [Using `bb`](docs/usage.md) | Configure projects, hold files, record verification evidence, and hand work over. |
| [BotBoard Studio](docs/studio.md) | Explore the architecture map, cards, decisions, observatory, and history. |
| [Starter workflow](defaults/start.md) | Agree interfaces and boundaries before parallel implementation. |
| [Coordinator sessions](docs/usage.md#join-a-coordinator) | Connect the supported Claude Code or Codex coordinator integration. |
| [Surface engineering](docs/theory/readme.md) | Principles behind small ownership boundaries and contract-first work. |
| [Project policies](defaults/readme.md) | Customize the editable rules installed in `.botboard/bundle/`. |
| [Protocol](protocol/README.md) | Read the v0 contracts and v1 design destination. |

Any CLI-capable worker can participate through `bb` independently of coordinator
provider integrations. You can also ingest a repo's BotBoard history into
[Recollect (UFS)](https://github.com/Percolation-Labs/ufs) (`ufs ingest --bb .`)
for local semantic graph queries over cards, messages, evidence, and modules.

## Contribute

Read [AGENTS.md](AGENTS.md) and the [implementation guide](lib/readme.md).

```sh
dune build
dune runtest        # test harness requires Python 3
```

Run `bb --version` for the build identifier or `bb --build-info` to inspect the
resolved binary path on `PATH`.

[MIT License](license)
