# Workflow scaffolds

The `.yml.example` files are inactive: GitHub does not schedule them. They explain the intended build and release graph without suggesting that unimplemented acceptance has passed. Review and activate them only when their commands and prerequisite metadata work.

The active `build.yml` builds packages and runs installed-client v0 acceptance on Linux and macOS. The release template invokes fail-closed stubs and is not an operational pipeline. Before activation, add artifact upload/download between runners, authenticated candidate downloads, exact verdict retention, real source/version binding and least-privilege publication credentials. Keep shell logic in documented `ci/` boundaries. No board credentials or board-ref mutations belong in these workflows.

Use an ordinary CI checkout. No task worktrees, branch-workspace manager, quiet-period service or P8 build-board publication is required. Full release acceptance belongs on release candidates; normal changes should run only appropriate checks.

`pages.yml` manually publishes the scripted interface-negotiation demo with the standard GitHub Pages actions. It does not publish development board state. Public projects can copy [the existing-board recipe](../../examples/github-pages/readme.md); deployment stays opt-in.
