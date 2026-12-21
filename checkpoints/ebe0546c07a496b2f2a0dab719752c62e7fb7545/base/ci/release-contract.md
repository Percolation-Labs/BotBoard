# Packaging and release contract

The remaining sections define the broader distribution destination.

| Status | Item |
| --- | --- |
| Works | v0 local packaging and installation; see [current install contract](../docs/install.md). CI builds and tests installed packages. |
| Available independently | [Homebrew source installation](../Formula/README.md). |
| Unimplemented | Hosted downloads and promotion; the release template stays inactive. |

## What P8 taught us

The reference was P8's release workflow, `core/ci/release.sh`, `release-accept.sh`, `install.sh` and `Formula/p8.rb`. This document contains the decisions needed here; contributors do not need a P8 checkout.

| Reference behavior | BotBoard decision |
| --- | --- |
| Local commands also used by CI | Keep; workflows should orchestrate documented interfaces |
| Package, checksum, publish candidate, install-test, promote | Keep the ordering and exact artifact evidence |
| Linux x86_64 and macOS arm64 | Initial target matrix; unsupported platforms fail clearly |
| Git tags identify accepted releases | Keep the intent; promotion records the exact tested candidate |
| Homebrew and direct installer share payload | Keep one layout and installation contract |
| Python wrapper, packs, browser acceptance and build-board refs | Omit; no corresponding BotBoard requirement |
| Worktree/branch machinery updates formula automatically | Omit; produce a reviewable formula change in the normal shared-tree flow |
| Broad shell dispatcher and recovery orchestration | Split by real responsibility as implementation grows; no copied framework |

## Package identity and contents

| Field | Value |
| --- | --- |
| Package | `botboard` |
| Executable | `bb` |
| Source | `https://github.com/Percolation-Labs/BotBoard` |
| `VERSION` | The executable version input, currently `0.0.15`; Dune generates the version module. |

Public opam release metadata remains part of publication work.

### Archive contents

Proposed binary archive: `botboard-<version>-<platform>.tar.gz`, containing one `botboard-<version>/` directory:

- `bin/bb`: executable built from the exact captured source tree.
- `share/botboard/`: README, protocol guide/specifications and reusable example bundles, preserving their relative paths. Include `defaults/bundle/` and module-local guidance; preserve their relative paths.
- Current local packages carry `VERSION`, `PLATFORM`, `BUILD` (source tree and compiler) and `source.tar.gz`. Hosted promotion also requires artifact checksums and acceptance identity as described below.
- License/notice files once the repository owner has selected terms.

### Exclusions and build source

Do not ship credentials, local board records, scratch, `_build`, or a developer checkout. Use an allowlist.

- Build from exact recorded source; do not mix a dirty prebuilt binary with archived HEAD.
- A disposable source archive directory is sufficient for release builds; no Git worktree is needed.
- Check external runtime library requirements on both targets rather than assuming a native binary is self-contained.

### Install layout and dependencies

- The prefix installer stages each payload under `PREFIX/libexec/botboard/install.*` and links `PREFIX/bin/bb`; documentation lives inside that slot at `share/botboard/`.
- Homebrew installs into its Cellar with its own executable and share paths.
- Dependencies must be measured and documented; Git is required for board operations, an OCaml toolchain should not be required for binary installs.

## Stages and interfaces

```text
exact source → build → pack + checksums → candidate upload
                                              ↓
                                download + install on every target
                                              ↓
                                accepted tag → default install + formula
```

[CI interfaces](README.md) name commands, inputs, outputs and failures. `release-plan.json` records the intended target matrix and stage dependencies. It is planning data, not a scheduler or implemented config parser.

### Tags and acceptance

| Tag | Marks |
| --- | --- |
| `v<version>` | The immutable candidate source. |
| `accepted/v<version>` | Its acceptance mark. |

- Acceptance must also bind artifact checksums; a source tag alone cannot identify a binary.
- Never replace accepted assets.
- Before promotion, verify every expected target's downloaded artifact and preserve the verdicts.
- A missing, failed or interrupted verdict blocks promotion. An upload is not acceptance.

### Default version and retries

- Default install selects the newest accepted version, never an arbitrary latest candidate.
- Explicit candidate installs may support diagnostics but must identify that status.
- Resume/retry must reconcile existing tags/assets against exact content, not overwrite mismatches.
- Do not force-push release refs or use `--clobber` to conceal identity conflicts.
- An older delayed promotion must not move the default version backwards.

### Trust and downloads

- A checksum detects changed bytes; it is not a substitute for trusting the distribution source.
- Download scripts for inspection, never prescribe piping network content into a shell.
- Authenticate private downloads without putting tokens in logs.
- Public unauthenticated curl instructions must not be advertised while the repo is private.

## Required acceptance

Test installation into an empty temporary prefix with no existing `bb` on PATH.

- **Check:** help, version, supported-platform behavior and included documentation/bundles.
- **Reject:** wrong checksums, malformed archives, escaping paths/symlinks, conflicting prefix files and missing assets.
- **Preserve:** a failed upgrade must preserve the previous usable installation; cleanup must be limited to installer-owned staging.

Further cases:

- V0 installed-client acceptance includes two-clone registration and handoff.
- Test default accepted-version selection separately from explicit-version installs.
- Homebrew tests must exercise the installed executable and the supported architecture; source builds and binary installs are different promises.

## Publishing prerequisites

- Complete repository metadata: maintainer/source are scaffolded; the owner has selected MIT. The root `license` notice is included in source and locally built archives. Advance the Homebrew source pin and carry that notice when publishing the next formula revision. Review notices for bundled third-party dependencies separately; MIT covers BotBoard itself.
- Generate consistent versions, implement packing and verify runtime dependencies for each platform.
- Implement checksums, safe staged installation, candidate publication and exact artifact acceptance.
- Decide authenticated private distribution versus an explicitly authorized public repository. Do not change visibility as a side effect of packaging.
- Implement promotion and formula generation, then activate the workflow templates. Provide real asset URLs and checksums; never publish template values.
- If public opam publication is wanted, add source archive URL/checksum and required metadata and validate an opam installation. An `.opam` file alone is not registry publication.

Work in small vertical slices: local package/install evidence first, hosted candidate and acceptance second, promotion/Homebrew third. This scaffold authorizes none of those runtime implementations by itself.
