# Installing and checking v0

Install `bb` with Homebrew, from source, or from a binary archive, then check it with the acceptance suite. Removal is covered at the end.

### Check which copy is running

Run `type -a bb` and `bb --build-info` to see the resolved executable and its
digest. `bb --version` includes the release and a short executable digest, such
as `bb 0.0.15 (build abc123def456)`, so different binary builds are distinguishable.
The build identifier describes the executable, not its bundled Studio assets;
use the package's `BUILD` record to identify the complete captured source.
An older installation may not support `--build-info` yet. Compare its absolute
path with the checkout's `_build/default/bin/main.exe`, then rebuild and reinstall
the complete package when you want the checkout's CLI and bundled Studio.
Updating a checkout alone does not replace the executable on PATH.

## Homebrew

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
bb --version
```

Homebrew may ask you to trust the formula:

```sh
brew trust --formula percolation-labs/botboard/botboard
```

The formula builds pinned source, uses Node 22 for Studio's web assets and an isolated opam switch for the OCaml toolchain and libraries. After tapping, `brew install botboard` also works.

## From source

The complete source installer includes both `bb` and Studio. It needs Git 2.30+,
Node.js 22.18+ with native TypeScript support, npm, and an opam switch with OCaml 5.4+.
Studio runs its small catalog generator directly as TypeScript;
[Node 22.18 enables type stripping by default](https://nodejs.org/api/typescript.html#modules-typescript).

On macOS, prepare the tools and checkout:

```sh
brew install git node opam
git clone https://github.com/Percolation-Labs/BotBoard.git
cd BotBoard
```

If you have no opam switch yet, create one:

```sh
opam init --bare
opam switch create bb-demo 5.4.1
eval "$(opam env --switch=bb-demo --set-switch)"
```

With an existing switch, use `eval "$(opam env)"` instead. From the checkout:

```sh
opam install . --deps-only
sh ci/install.sh --prefix "$HOME/.local"
export PATH="$HOME/.local/bin:$PATH"
bb --version
```

Allow opam to install any system libraries it reports as missing. The first
build downloads OCaml dependencies and Studio's npm packages and can take
several minutes. Choose another prefix to keep an existing installation intact.

`opam install .` installs the OCaml library and CLI into the active switch;
it does **not** bundle Studio. Use Homebrew or the prefix installer for
`bb studio`. Python 3 is needed only for the acceptance tests.

## From a binary archive

A matching-platform package needs Git but no OCaml toolchain. Keep the adjacent `.sha256` file with the archive:

```sh
sh ci/install.sh --archive /path/to/botboard-0.0.15-darwin-arm64.tar.gz --prefix "$HOME/.local"
```

Build one with `sh ci/release.sh pack dist`. Hosted binary downloads are not published.

## How installation works

Homebrew installation and removal are available through the [public source tap](../Formula/README.md). It manages its own Cellar and dependencies; the prefix installer described below is an alternative.

### Source installation

Source requirements: Git 2.30+, Node.js 22.18+ with native TypeScript support, npm, and an opam switch with OCaml 5.4+, Dune 3.21+ and the packages declared in `dune-project`. Run `opam install . --deps-only`, activate `opam env`, then `sh ci/install.sh --prefix DIR`. The source installer builds the Studio static client and OCaml MCP server into the same verified package as `bb`.

The opam library package is `botboard`; the executable is `bb`. No shell alias is necessary.

The source installer:

1. snapshots an explicit product allowlist with a private Git index,
2. archives that exact Git tree,
3. builds in a temporary source directory,
4. and invokes the same verified binary installer.

Uncommitted product changes are included in the snapshot; `BUILD` records its exact tree and compiler, and `source.tar.gz` contains the corresponding source. It does not mislabel a dirty build as HEAD. Source index and checkout remain untouched; no worktree is created.

### Packing

- `ci/release.sh pack OUT` produces a platform/version archive and adjacent checksum file. It refuses to overwrite an existing archive.
- `ci/release.sh sums OUT` writes combined checksums.

GitHub CI builds and tests installed packages on Linux x86_64 and macOS arm64; actual runner outcomes must be checked before claiming both platforms passed.

### Binary installation

For binary installation, pass `--archive FILE --prefix DIR`. Keep `FILE.sha256` alongside it and obtain both from a trusted source.

- The installer checks checksum, platform, archive entry types/paths and binary version before switching the executable.
- It refuses an unrelated existing `bb`.
- Prefix paths may contain spaces.
- No download, sudo, compiler or Python is required for archive installation.

### Layout and rollback

Each install is staged under `PREFIX/libexec/botboard/install.*`; `PREFIX/bin/bb` is an atomically replaced relative symlink. Documentation is inside each installation at `share/botboard/README.md`.

- Previous installations are retained for rollback, not deleted automatically. To roll back, point that symlink to a known previous installation.
- Remove an old installation only after it is no longer referenced and no process needs it.
- An interrupted staging copy can leave an unused install directory; it cannot replace the previous executable pointer.

## Check the installed client

Run this from the source checkout to exercise the installed client against disposable Git repos:

```sh
python3 test/integration.py PREFIX/bin/bb
```

The suite covers local/remote authority, competing claims, lost push response, receipt identity, exact evidence, policy pinning, shared-index preservation and reachable handoff. It does not prove shared-file publication, which is not implemented.

## Not yet implemented

Hosted binary download discovery, default accepted-version selection, promotion, binary Homebrew formula generation and public opam submission are not implemented.

The pinned-source Homebrew formula is implemented. The source repository is public. The current source is MIT licensed. Local installability does not imply a published binary release; the Homebrew source pin must be advanced to ship later source changes.

## Remove an installation

| Installed with | Remove with |
| --- | --- |
| Homebrew | `brew uninstall botboard`; optionally remove the tap with `brew untap percolation-labs/botboard`. No custom uninstall script is involved. |
| opam | Activate the original switch and run `opam remove botboard`. |
| Prefix installer | The guarded removal below. |

### Prefix installation

Close running `bb` commands, set `bb_prefix` to the prefix used at installation and run this guarded removal, which refuses an unrelated `bb`. Do not remove the entire prefix: it can contain other tools.

```sh
bb_prefix="$HOME/.local"
case "$(readlink "$bb_prefix/bin/bb")" in
  ../libexec/botboard/install.*/bin/bb)
    rm "$bb_prefix/bin/bb" && rm -rf "$bb_prefix/libexec/botboard"
    ;;
  *) printf '%s\n' 'No installer-owned bb found at this prefix; nothing removed.' ;;
esac
```

The prefix installer owns `bin/bb` only when it is the relative symlink into `libexec/botboard/install.*/bin/bb`. Removing that link and `libexec/botboard` also removes all retained versions and their bundled docs/source. If the link was manually replaced or already removed, inspect the remaining installation directories before removing them yourself.

### What uninstall leaves

Uninstall does not touch Git repositories, local/remote `refs/heads/botboard`, repository `botboard.*` Git configuration, checkpoints, registered bundles or scratch. Removing project data is a separate deliberate action. No service needs stopping; finish any currently running CLI command first.
