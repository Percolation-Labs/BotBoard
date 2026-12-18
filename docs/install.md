# Installing and checking v0

## Homebrew

```sh
brew tap percolation-labs/botboard https://github.com/Percolation-Labs/BotBoard.git
brew install percolation-labs/botboard/botboard
bb --version
```

Homebrew may ask you to trust the formula: `brew trust --formula percolation-labs/botboard/botboard`. The formula builds pinned source; Homebrew supplies OCaml, Dune and the checksummed JSON dependency. After tapping, `brew install botboard` also works.

## From source

With Git 2.30+, OCaml 4.14+, Dune 3+ and Yojson through opam:

```sh
opam install . --deps-only
eval "$(opam env)"
sh ci/install.sh --prefix "$HOME/.local"
export PATH="$HOME/.local/bin:$PATH"
bb --version
```

Or `opam install .` into the current switch. Python 3 is needed only for the acceptance tests.

## From a binary archive

A matching-platform package needs Git but no OCaml toolchain. Keep the adjacent `.sha256` file with the archive:

```sh
sh ci/install.sh --archive /path/to/botboard-0.0.15-darwin-arm64.tar.gz --prefix "$HOME/.local"
```

Build one with `sh ci/release.sh pack dist`. Hosted binary downloads are not published.

## How installation works

Homebrew installation and removal are available through the [public source tap](../Formula/README.md). It manages its own Cellar and dependencies; the prefix installer described below is an alternative.

Source requirements: Git 2.30+, an opam switch with OCaml 4.14+, Dune 3+ and Yojson. Run `opam install . --deps-only`, activate `opam env`, then `sh ci/install.sh --prefix DIR`. Or use `opam install .` to install into the current switch. The opam library package is `botboard`; the executable is `bb`. No shell alias is necessary.

The source installer snapshots an explicit product allowlist with a private Git index, archives that exact Git tree, builds in a temporary source directory and invokes the same verified binary installer. Uncommitted product changes are included in the snapshot; `BUILD` records its exact tree and compiler, and `source.tar.gz` contains the corresponding source. It does not mislabel a dirty build as HEAD. Source index and checkout remain untouched; no worktree is created.

`ci/release.sh pack OUT` produces a platform/version archive and adjacent checksum file. It refuses to overwrite an existing archive. `ci/release.sh sums OUT` writes combined checksums. GitHub CI builds and tests installed packages on Linux x86_64 and macOS arm64; actual runner outcomes must be checked before claiming both platforms passed.

For binary installation, pass `--archive FILE --prefix DIR`. Keep `FILE.sha256` alongside it and obtain both from a trusted source. The installer checks checksum, platform, archive entry types/paths and binary version before switching the executable. It refuses an unrelated existing `bb`. Prefix paths may contain spaces. No download, sudo, compiler or Python is required for archive installation.

Each install is staged under `PREFIX/libexec/botboard/install.*`; `PREFIX/bin/bb` is an atomically replaced relative symlink. Previous installations are retained for rollback, not deleted automatically. To roll back, point that symlink to a known previous installation. Documentation is inside each installation at `share/botboard/README.md`. Remove an old installation only after it is no longer referenced and no process needs it. An interrupted staging copy can leave an unused install directory; it cannot replace the previous executable pointer.

Run `python3 test/integration.py PREFIX/bin/bb` from the source checkout to exercise the installed client against disposable Git repos. The suite covers local/remote authority, competing claims, lost push response, receipt identity, exact evidence, policy pinning, shared-index preservation and reachable handoff. It does not prove shared-file publication, which is not implemented.

Hosted binary download discovery, default accepted-version selection, promotion, binary Homebrew formula generation and public opam submission are not implemented. The pinned-source Homebrew formula is implemented. The source repository is public. Local installability does not imply a published binary release or selected license.

## Remove an installation

For Homebrew, run `brew uninstall botboard`; optionally remove the tap with `brew untap percolation-labs/botboard`. No custom uninstall script is involved.

For opam, activate the original switch and run `opam remove botboard`. For a prefix installation, close running `bb` commands, set `bb_prefix` to the prefix used at installation and run this guarded removal, which refuses an unrelated `bb`. Do not remove the entire prefix: it can contain other tools.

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

Uninstall does not touch Git repositories, local/remote `refs/heads/botboard`, repository `botboard.*` Git configuration, checkpoints, registered bundles or scratch. Removing project data is a separate deliberate action. No service needs stopping; finish any currently running CLI command first.
