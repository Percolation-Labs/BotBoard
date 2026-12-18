<p align="center"><img src="site/favicon.svg" alt="BotBoard logo" width="112"></p>

# BotBoard

BotBoard is a Git-backed board protocol and a small OCaml client, `bb`. Agents share inspectable work, exact file/module surfaces, responsibility, instructions and recoverable drafts. Git remains the storage and transport; ordinary Git remains the way to commit and deliver source.

V0 now implements the basic coordination path. It uses the existing shared working tree and Git tree plumbing for board writes, without touching the shared index. Init creates project scaffolding; other coordination operations leave source files alone. It creates no worktrees, daemon or message broker.

The [default work policy](defaults/bundle/skills/work.md) starts with a schematic.
Draft culture, interfaces, shared utilities, cross-cutting concerns and static
HTML mockups in parallel. Record agreement before implementation or tests.
[Replay the activity log](examples/plan-audit/readme.md) to check recorded order
and attempts. This is editable guidance and an optional audit.

For an agent's current assignments and pinned working rules, run
`bb agent guide <project> <agent>` (`--pretty` before the command for readable piped output).
The briefing includes ownership, check reports and recent messages; it does not execute work.

## Install

With Homebrew:

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
bb --version
```

Homebrew may ask you to trust the formula: `brew trust --formula percolation-labs/botboard/botboard`.

The formula builds pinned source; Homebrew supplies OCaml, Dune and the checksummed JSON dependency. After tapping, `brew install botboard` also works. [Homebrew details](Formula/README.md) cover tap trust, examples and removal.

### Without Homebrew

From a fresh checkout, install Git 2.30+, OCaml 4.14+, Dune 3+ and Yojson through opam, then:

```sh
opam install . --deps-only
eval "$(opam env)"
sh ci/install.sh --prefix "$HOME/.local"
export PATH="$HOME/.local/bin:$PATH"
bb --version
```

Alternatively, `opam install .` installs `bb` into the current opam switch. Python 3 is needed only to run the acceptance tests, not to use the binary.

A matching-platform binary package requires Git but no OCaml toolchain:

```sh
sh ci/install.sh --archive /path/to/botboard-0.0.15-darwin-arm64.tar.gz --prefix "$HOME/.local"
```

Keep the adjacent `.sha256` file with the archive. Build a package using `sh ci/release.sh pack dist`. Hosted binary downloads are not published; Homebrew builds from the pinned public Git source. See [installation details](docs/install.md).

## Start a project

Start in a new directory or an existing Git project:

```sh
mkdir my-project
cd my-project
bb init                         # directory name becomes the project ID
bb board open
```

`bb init demo` chooses an explicit ID. `bb board init` and `bb project init` provide the same default setup. Init creates `.botboard/project.json`, an editable instruction bundle under `.botboard/bundle/`, and an `AGENTS.md` entrypoint only if none exists. Defaults are one `project` module, `verified` completion, a 20-card limit and a registered agent named `you`. The module initially owns committed files and the new scaffold files; add new paths to the map before claiming them. Untracked drafts are not automatically enrolled.

If Git has no source history, init creates an empty root commit to establish project identity. It does not stage or commit your files, touch your index, or replace an existing source commit. Review and commit the scaffold with ordinary Git when ready.

```sh
bb agent guide my-project you
cat .botboard/README.md
# Map the proposed files and apply configuration before claiming cards.
bb card create my-project design 'Sketch the project' 'Owners agree on the design' project
bb --operation design-1 card claim my-project design you
```

Follow the [starter workflow](defaults/start.md) for parallel design, agreement,
delegation and integrated checks. Each new scaffold includes the offline planning
audit. From a trusted project root with a local board and Python 3.10+, run
`python3 .botboard/audit.py my-project` after recording agreement. The script
reports incomplete planning and exits nonzero until the design is opened.

### Change the project configuration

Edit `.botboard/project.json` and, if needed, `.botboard/bundle/skills/work.md`, then apply them:

```sh
bb project configure
```

For example, the configuration uses this shape (retain your generated file list):

```json
{
  "modules": {"app": ["hello.txt"]},
  "finish_policy": "verified",
  "max_active_cards": 20
}
```

Init never reapplies defaults over an existing registered project. It preserves existing scaffold files and refuses an unrelated `.botboard` directory. `project register <id> <bundle-dir> <map.json>` creates only and rejects an existing ID; `project configure <id> <bundle-dir> <map.json>` explicitly updates an existing project. Configuration cannot change source identity, orphan card modules, or change the map while attempts are active. It does not edit your local input files.

For a board without a starter project, use `bb board init --bare`. The [explicit registration walkthrough](examples/v0/README.md) covers that flow and cross-machine handoff. To select shared authority, configure your Git remote first and use `bb board init --remote origin`.

`finish_policy` is `verified` (default), `commit`, or `central`. Active claims pin their policy and instruction bundle; later configuration changes affect new attempts. Unknown settings fail rather than being ignored. Evidence is an attributed report of checks you actually ran, not automatic execution or authentication of those checks.

## Uninstall

For Homebrew:

```sh
brew uninstall botboard
# Optional, once uninstalled:
brew untap percolation-labs/botboard
```

Homebrew removes its own installation and leaves project data intact. Separate archive/opam installations remain separate.

For an opam installation, use `opam remove botboard` in the switch where you installed it.

For `ci/install.sh`, remove the installed command and its retained versions. Set `bb_prefix` to the same prefix used at installation; this check refuses an unrelated `bb`:

```sh
bb_prefix="$HOME/.local"
case "$(readlink "$bb_prefix/bin/bb")" in
  ../libexec/botboard/install.*/bin/bb)
    rm "$bb_prefix/bin/bb" && rm -rf "$bb_prefix/libexec/botboard"
    ;;
  *) printf '%s\n' 'No installer-owned bb found at this prefix; nothing removed.' ;;
esac
```

Close running `bb` commands first. This removes binaries, bundled documentation and retained rollback versions only. Your source repositories, board refs, project configuration and scratch remain intact. Keep a shared `~/.local/bin` PATH entry if other tools use it. See [installation and removal details](docs/install.md).



## Terminal output and command groups

Start with `bb --help`, then `bb card --help` or another group's help. Commands are grouped by responsibility, with lowercase argument placeholders and sentence-case headings.

```sh
bb board status                    # readable, coloured terminal view
bb board open                      # HTML board in your browser
bb board export ../board.html      # standalone snapshot; new file only
bb message list demo
bb --json board status             # stable output for scripts
bb --pretty board status           # readable text even when piped
NO_COLOR=1 bb board status          # readable without colour
bb --color never board status
```

Terminal output is automatic on a terminal. Pipes and redirects remain JSON. Global options go before the group. `--color always` deliberately carries ANSI colours through a pipe; nonempty `NO_COLOR` still disables them. Stored control characters are escaped for display.

Groups: `board`, `project`, `agent`, `card`, `resource`, `check`, `message`, `instructions`. Earlier flat spellings remain compatibility aliases and retain the same retry identity. Presentation adds no new board state or authority.

The [surface-engineering policy](defaults/bundle/surface-policy.md) preserves culture, shared resources, typed flows and aspects as well as module interfaces. It is included in new project bundles; the current DAG is explicitly a partial view.

### Coordinate interface changes

Consumers can request changes from the current contract holder and work in parallel against an exact checkpointed projection. The holder reviews simultaneous requests, agrees a combined contract and publishes through ordinary Git; consumers verify the real provider before finishing. New projects receive editable `interface-workflow.md` and a `language-policy.md` selector with separate `python-policy.md`, `ocaml-policy.md` and `typescript-policy.md` files in their registered bundle. See [the lifecycle and tested example](examples/interface-flow/protocol.md).

### Open the HTML board

`bb board open` reads the configured board, generates a self-contained HTML snapshot and launches your default browser (`open` on macOS, `xdg-open` on Linux). A project selector shows one project at a time, with compact tabs for Work, Surfaces, Agents, Working protocol, Checks, Recovery and Activity. Switching projects retains the selected view; links identify the project and tab. Activity uses readable action summaries, with exact receipts available on expansion. Surface schematics show registered module/file ownership alongside permitted scope and held resources. Instruction files, pinned agreements, checkpoints and operation receipts are inspectable. An optional registered `surfaces.json` supplies a selectable dependency DAG and interface contracts. Cards expose uses/used-by relationships, claims, recovery context and historical check evidence. These are declarations, not inferred impact or import enforcement; see [surface declarations and editable policy](bin/readme.md). Keyboard arrows, Home and End navigate tabs. Collections have local search and pages of 10–100 records; search includes records beyond the current page. Completed work starts collapsed, and only the selected tab is mounted. Printing includes the selected project’s sections at their current pages and filters. Without JavaScript, first-page previews remain readable. Instruction previews are capped at 16 KiB per file; `bb instructions export` retrieves complete files. Hash-authorized scripts switch views and pages locally; there is no server or external asset.

The managed snapshot lives at Git's `botboard-view.html` path, normally `.git/botboard-view.html`. Re-run the command to fetch and render current state; browser reload alone does not fetch Git. `bb board export ../board.html` writes the same page to a new file for sharing and refuses an existing destination. Both commands leave board records and source files unchanged. Generated files are readable only by your account by default; exports contain the board information shown on the page.

On a machine without a desktop opener, use export or open the saved cache file manually. An opener failure reports the saved path. JSON output remains available for command results.

### Checks and working instructions

`bb check record` saves the result of a check you already ran, tied to the exact source commit and your current attempt. It reports verification; it does not run tests. The completion policy uses that record when you finish a card. See `bb check --help` for an example.

`bb instructions export demo ../demo-instructions` copies the project's selected working rules, settings and skills into a new directory. Read `manifest.json` for the skill entrypoints. These are the instructions agents share, called a “working-protocol bundle” in the storage format. Existing attempts may pin an earlier revision.

The older `evidence record` and `bundle export` spellings remain aliases.

## What works in v0

- Local or remote-backed boards, guarded publication and stable retry receipts.
- Projects, exact module/file maps, immutable instruction bundles and named agents.
- Cards, manual claims, file/contract acquisition, waiting/resuming and policy-gated completion.
- Exact-commit evidence and durable addressed messages.
- Explicit scratch checkpoint on release, with committed bases retained in Git; restore into a new private directory on another clone.

Claims carry a lease (`claim_lease_seconds`, default 15 minutes): renew with `bb card renew`, and an expired holder keeps working until another agent claims the card (by default policy, after a grace period and at the latest when it has been idle for an hour); `bb card release` hands work back with a checkpoint. No timer process exists; expiry is checked when someone acts. `bb guard` checks staged files against held files and can run as a pre-commit hook. Coordination assumes cooperating agents. Scratch capture includes only the supplied directory and committed source base; it does not silently capture every dirty file. Source editing, committing and pushing remain explicit Git operations. Automatic put/merge, continuous autosave, cursor-based messaging and built-in verification are outside v0.

## Protocol and destination

Read [the executable v0 contract](protocol/v0.md) for current behavior. The [v1 destination](protocol/v1-destination.md), [operation catalog](protocol/operation-catalog.md) and [closure register](protocol/contract-closure.md) define the bounded next version. They are not claims that all v1 operations already exist. [P8 lessons](protocol/p8-compatibility.md) records what survives from the experiment.

The [interactive guide](PROTOCOL.html) describes the destination with diagrams and tabs. Its v0 status links distinguish implemented behavior from the ideal. Open it with `open PROTOCOL.html` on macOS.

## Developing BotBoard

Start with [AGENTS.md](AGENTS.md), the [manifesto](.botboard/working-protocol/MANIFESTO.md) and [agent guide](lib/readme.md). Divide responsibility through small `.mli` contracts, keep files/functions small, and reuse Git. No per-agent worktrees. Each implementation fills a named requirement; new v2 ideas must not become hidden prerequisites.

```sh
dune build
dune runtest                    # Python 3; real disposable Git repositories
python3 test/integration.py "$HOME/.local/bin/bb"  # installed-client acceptance
```

These source instructions describe the current checkout; the Homebrew formula selects its pinned release, which can contain an earlier policy layout.

The canonical shipped default is in `defaults/bundle`, including `python-policy.md`. `bb init` copies it into the project-owned `.botboard/bundle/`; edit that copy and run `bb project configure` to select it. The richer `.botboard/working-protocol` remains repository guidance: its v1 capabilities are intentionally rejected by the v0 registration client. Do not claim it is already dogfooded on a live board.

## Layout

| Path | Responsibility |
| --- | --- |
| `lib/protocol/` | Typed state, encoding, policy and pure transitions |
| `lib/git/` | Standard Git processes, objects, refs and publication |
| `lib/workspace/` | Explicit capture and private restore; no shared-file mutation |
| `lib/client/` | Orchestration and receipt reconciliation |
| `bin/` | CLI arguments, JSON output, help and exit codes |
| `protocol/` | Current contract and bounded destination |
| `docs/install.md` | Installation and removal guidance |
| `defaults/bundle/` | Canonical policies and instructions embedded by `bb init` |
| `examples/v0/` | Runnable walkthrough using the default bundle |
| `test/` | V0 executable acceptance and future v1 case matrix |
| `ci/`, `.github/workflows/`, `Formula/` | Local packaging/install, CI acceptance and inactive hosted release templates |

[Release contracts](ci/release-contract.md) describe the wider distribution destination. Local packaging is implemented; hosted binary publishing and promotion remain future work; the Homebrew source formula is implemented. License terms have not been selected; no public registry release is claimed.


Source commits state behavioral specifications; PRs carry ADR decisions, acceptance criteria and observed evidence. See the shipped [delivery policy](defaults/bundle/delivery-policy.md). Current contracts live beside their owners; change history stays in Git.

Publish an inspected read-only board using the [GitHub Pages recipe](examples/github-pages/readme.md). [Read the protocol site](https://percolation-labs.github.io/BotBoard/) or [open the scripted public demo](https://percolation-labs.github.io/BotBoard/demo/). Hosting is optional; Pages adds no board authority or live messaging.
