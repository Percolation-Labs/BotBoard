# Installing and checking v0

Homebrew installation and removal are available through the [private source tap](../Formula/README.md). It manages its own Cellar and dependencies; the prefix installer described below is an alternative.

Source requirements: Git 2.30+, an opam switch with OCaml 4.14+, Dune 3+ and Yojson. Run `opam install . --deps-only`, activate `opam env`, then `sh ci/install.sh --prefix DIR`. Or use `opam install .` to install into the current switch. The opam library package is `botboard`; the executable is `bb`. No shell alias is necessary.

The source installer snapshots an explicit product allowlist with a private Git index, archives that exact Git tree, builds in a temporary source directory and invokes the same verified binary installer. Uncommitted product changes are included in the snapshot; `BUILD` records its exact tree and compiler, and `source.tar.gz` contains the corresponding source. It does not mislabel a dirty build as HEAD. Source index and checkout remain untouched; no worktree is created.

`ci/release.sh pack OUT` produces a platform/version archive and adjacent checksum file. It refuses to overwrite an existing archive. `ci/release.sh sums OUT` writes combined checksums. GitHub CI builds and tests installed packages on Linux x86_64 and macOS arm64; actual runner outcomes must be checked before claiming both platforms passed. Local validation in this task covers macOS arm64 only.

For binary installation, pass `--archive FILE --prefix DIR`. Keep `FILE.sha256` alongside it and obtain both from a trusted source. The installer checks checksum, platform, archive entry types/paths and binary version before switching the executable. It refuses an unrelated existing `bb`. Prefix paths may contain spaces. No download, sudo, compiler or Python is required for archive installation.

Each install is staged under `PREFIX/libexec/botboard/install.*`; `PREFIX/bin/bb` is an atomically replaced relative symlink. Previous installations are retained for rollback, not deleted automatically. To roll back, point that symlink to a known previous installation. Documentation is inside each installation at `share/botboard/README.md`. Remove an old installation only after it is no longer referenced and no process needs it. An interrupted staging copy can leave an unused install directory; it cannot replace the previous executable pointer.

Run `python3 test/integration.py PREFIX/bin/bb` from the source checkout to exercise the installed client against disposable Git repos. The suite covers local/remote authority, competing claims, lost push response, receipt identity, exact evidence, policy pinning, shared-index preservation and reachable handoff. It does not prove unimplemented lease expiry or shared-file publication.

Hosted binary download discovery, default accepted-version selection, promotion, binary Homebrew formula generation and public opam submission are not implemented. The pinned-source Homebrew formula is implemented. The repo stays private; no publication or license choice is implied by local installability.

## Remove an installation

For Homebrew, run `brew uninstall botboard`; optionally remove the tap with `brew untap percolation-labs/botboard`. No custom uninstall script is involved.

For opam, activate the original switch and run `opam remove botboard`. For a prefix installation, follow the guarded uninstall commands in the repository [README](../README.md#uninstall), replacing `bb_prefix` with your installation prefix. Do not remove the entire prefix: it can contain other tools.

The prefix installer owns `bin/bb` only when it is the relative symlink into `libexec/botboard/install.*/bin/bb`. Removing that link and `libexec/botboard` also removes all retained versions and their bundled docs/source. If the link was manually replaced or already removed, inspect the remaining installation directories before removing them yourself.

Uninstall does not touch Git repositories, local/remote `refs/heads/botboard`, repository `botboard.*` Git configuration, checkpoints, registered bundles or scratch. Removing project data is a separate deliberate action. No service needs stopping; finish any currently running CLI command first.

For the local playground, the prefix is `/Users/sirsh/code/bb-playground/.tools`. Its project and bare remote remain usable after reinstalling bb. The top-level playground README includes the activation and project walkthrough. Already-built archives retain the documentation captured when they were packaged; these updated uninstall instructions live in the source README until the next package build.
