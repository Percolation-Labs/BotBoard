# Build and release interfaces

Implemented v0: `release.sh pack OUT`, `release.sh sums OUT` and `install.sh --prefix DIR [--archive FILE]`. See [installation](../docs/install.md).

`release.sh pack` writes exactly the archive path to stdout; build progress goes
to stderr so `install.sh` and other callers can capture that path directly.

Hosted publish/accept/promote/formula commands below remain proposed and fail closed. Build locally with `dune build`; no separate setup framework is needed.

## Entry points

| Entry point | Inputs | Required output / failure contract |
| --- | --- | --- |
| `release.sh pack <out>` | Exact captured source tree, VERSION, target toolchain | Versioned archive and source/toolchain manifest; refuse inconsistent inputs |
| `release.sh sums <out>` | Complete target assets | SHA256SUMS for matching archives; fail when no archive exists |
| `release.sh publish <out>` | Candidate tag, assets, host credentials | Candidate release; mismatched existing identity fails, no acceptance implied |
| `release.sh accept <source> <verdict-dir>` | Downloadable candidate, expected checksums, target | Installed-package checks and durable verdict binding version/source/platform/checksum; failure remains failure |
| `release.sh promote <version> <verdict-dir>` | All target verdicts and unchanged candidate assets | Accepted tag and default-version eligibility; absent/failed evidence blocks |
| `release.sh formula <assets> <output>` | Accepted version, real URLs and checksums | Reviewable formula file; no source branch or worktree creation |
| `install.sh --prefix <dir> [--archive <file>]` | Local source or checksummed archive, target platform | Verified staged install, preserve previous install on failure; unsupported platform fails clearly |

## Design rules

- Local packing/install should work without GitHub; hosting belongs only at the publication boundary.
- Use standard Git, archive, checksum and host tools; do not add a service or generic plugin framework.
- Split implementation scripts by responsibility when needed, not one growing dispatcher.

See [release contract](release-contract.md).

## Plans and templates

The JSON plan and workflow templates communicate intended sequencing. They are not runnable release machinery. Do not add empty green jobs for missing stages.

Real acceptance must download published bytes rather than testing the producer's build directory.

## Standard source formatting

`sh ci/format.sh` checks OCaml sources and interfaces under bin, lib and test using ocamlformat 0.30.0 and the checked-in .ocamlformat. The build workflow installs that version and runs the gate.

File/function caps are delivery requirements, checked explicitly until a size gate is selected; ocamlformat does not enforce them.

## Installed onboarding journey

The separate `onboarding` CI job consumes the installed BB artifact and a pinned
UF revision. UF dependencies belong to this integration job, not BotBoard's
core package. The native journey also runs locally:

```sh
opam exec -- dune exec test/onboarding.exe -- /absolute/bin/bb /absolute/bin/uf /absolute/share/botboard/studio
```

It builds and calls a typed UF starter with both initialization orders, maps and
guards a source edit, commits, interrupts and resumes a card, executes a real
check, finishes and audits, then reads the installed Studio application and
board view. Missing tools or assets fail explicitly. The journey creates its own
repositories and loopback processes and cleans only those resources.
