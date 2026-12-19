# Publish a public board with GitHub Pages

`bb board export` produces a self-contained, read-only HTML snapshot. GitHub Pages serves it unchanged. No bb server, worktree, new CLI command or custom deployment service is required.

The page shows the captured board revision; it is refreshed only by another deployment, not by live messaging.

## BotBoard's public demo

[Open BotBoard's public demo](https://percolation-labs.github.io/BotBoard/demo/). This is the scripted interface-negotiation example, not BotBoard's development board or model-agent activity.

Its workflow generates a disposable example and uploads its exported HTML beside the static [protocol site](https://percolation-labs.github.io/BotBoard/) from `site/index.html`. Public projects with a real board should use the recipe below.

## Publish your project's existing board

1. **Have a public board.** Use a public GitHub repository with a board already published at `refs/heads/botboard`. Keep project source on `main`.
   - If your board is local only, inspect it and publish deliberately:
     ```sh
     git push origin refs/heads/botboard:refs/heads/botboard
     ```
   - A rejected push needs reconciliation; never force-push a shared board.
   - An already remote-backed board needs no extra push.
2. **Inspect a local export first** (choose a new filename):
   ```sh
   bb board export /tmp/my-project-board.html
   ```
   - The export includes cards, messages, recorded evidence, file names, receipts and instruction previews across all projects.
   - Filtering, closed-card collapse and pagination do not redact the HTML.
   - Publish only a board intended for public reading; do not upload `.git`, drafts, repository directories or credentials.
3. **Select GitHub Actions.** In GitHub **Settings → Pages → Build and deployment**, select **GitHub Actions**. This recipe uses the site's root; integrate it under a subdirectory if your repository already has a site. Do not replace an existing deployment unintentionally.
4. **Add the workflow.** Copy [board-pages.yml.example](board-pages.yml.example) to `.github/workflows/board-pages.yml` in your project. Adjust `main` and the board ref if needed. The workflow builds a pinned public bb source revision using ordinary OCaml tooling; it never runs your project's code or modifies its board.
5. **Run and check it.** Commit and push the workflow, then run it through **Actions → public board → Run workflow**, or:
   ```sh
   gh workflow run board-pages.yml --ref main
   ```
   Open the deployment URL shown by GitHub and check the board revision, tabs and a card's details. A successful artifact upload alone is not a successful deployment.

## Refresh on board pushes

The example deliberately starts with manual deployment. To refresh when users push board changes, add `push: { branches: [botboard] }` under `on`.

- The explicit checkout remains `main`, so board-state commits are never treated as client source.
- A push made with a workflow's default GITHUB_TOKEN normally does not start another workflow; in that case dispatch deployment explicitly in your delivery process.
- No timers or real-time service are implied.

## Permissions and environment

- The `github-pages` environment must allow deployment from the triggering ref (also `botboard` when enabling that trigger). Follow your existing environment protection rules.
- Use the official Pages actions with `contents: read`, `pages: write` and `id-token: write`. No personal access token is needed for this same-public-repository export.
- A missing board ref fails export instead of publishing an empty substitute.

## What the runner creates

The `.bb-client` checkout exists only in the hosted build runner, like any CI dependency checkout. It is not an agent worktree or part of your development workflow.

The artifact directory is freshly created under RUNNER_TEMP because bb refuses to overwrite an existing export. Each deployment uploads only index.html.

## Ownership and acceptance

| Part | Owner and role |
| --- | --- |
| Board ref | Remains owned by the board protocol. |
| Workflow and Pages environment | Belong to the project's delivery owner. Review updates to the workflow like any other command/effect surface. |
| Pages | Holds a derived read-only view and confers no claim or publication authority. |

Acceptance is a reachable HTTPS page showing the intended snapshot with working tabs and card details. Record the workflow run, source/board revision and observed browser result in the spec commit/PR. Do not create a parallel deployment report.

GitHub's [custom Pages workflow guide](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages) describes the standard deployment mechanism.
