# BotBoard Studio

BotBoard Studio is bundled with the `bb` CLI. It is a local, project-aware schematic, card board and source viewer; Studio remains a client of the BotBoard protocol and is not part of the `bb` core API.

## UX style

Studio follows [Surface engineering for UX](../defaults/bundle/surface-policy.md#surface-engineering-for-ux-ux-1): stable meaning, deliberate visual exploration and a coherent result. These hints ship in the starter policy bundle; they are guidance, not runtime rules enforced by `bb`.

The chosen direction is Blue Hour: precise, quiet and editorial, with square cards, fine rules and a restrained blue accent. Dark mode uses charcoal surfaces. Keep the expressive schematic beside a calm inspector; the signature comes from typography, card anatomy and linked evidence as much as colour.

- Map cards have an icon and title, useful description, ruled metadata and an explicit drill-down where available. Label edges and distinguish their check states.
- Work cards use compact titles, slim edges and clear footers. Done remains collapsed initially. Keep the dashboard on the right and the sidebar handle centred on its edge.
- Inspector destinations use icons, explanatory text and arrows. Preserve context when following source, related surfaces and evidence.
- Commit and decision prose uses an editorial reading measure, paragraphs, section labels and lists. Keep full file paths and the original record available.
- Keep controls out of the canvas, avoid decorative status dots and extra headings, and conserve vertical space. Express personality through tone, material and composition without moving targets or inventing state.

Compare real content with the approved direction in both themes. A larger card or a new palette alone does not preserve the design.

## Launch

Install the complete Homebrew or prefix package using the [install guide](install.md).
A plain `opam install .` or `dune build` supplies the CLI but not the bundled Studio.

For a new project:

```sh
mkdir my-app && cd my-app
bb init
bb card create my-app login 'Add login' 'A user can sign in' project
printf '\n.studio-token\n.studio-log\n' >> .git/info/exclude
bb studio
```

For an existing project, run `bb init` once in its root if it has no board yet.
Then choose one launch command:

```sh
bb studio
bb studio --port 7350
bb studio --no-open
bb studio --no-open --port 7350
```

The command starts the bundled local server with the current Git root, serves its bundled web assets and opens `http://127.0.0.1:7340/` unless `--no-open` is supplied. Repeated launches reuse the running project’s port. An explicit different `--port` requires stopping that server first. Each project gets its own server state and derives its schematic from that project's `.botboard/project.json`; it does not use a checked-in Studio fixture. `BB_BIN` can select a specific compatible `bb` executable for local development and acceptance runs.

The archive/prefix package contains `share/botboard/studio/server/main` and `share/botboard/studio/dist`. The source installer builds these before packaging. A running server does not need Node or an OCaml toolchain after installation.

The launcher returns to the shell while the server keeps running. Open the
printed URL if your browser did not open automatically. If the port is already
in use, choose another with `bb studio --port 7350`. `bb board open` is a
separate, read-only HTML snapshot; Studio is the live project UI.

### Workspace and appearance

The sidebar opens Map, Agents, Cards, Reviews, Specs, Decisions and History.
Collapse it using the handle halfway down the sidebar edge. Click it, use
Enter/Space, or pull it left to collapse and right to expand. The navigation
icons keep their labels as tooltips.
**Controls** lives at the bottom of the sidebar and reveals write and draft
actions. It starts off; search, evidence and read-only navigation remain available.

Use **Dark mode** or **Light mode** in the sidebar to change the palette,
including the schematic and source reader. Studio initially follows the system
theme, then remembers your choice in this browser. Sidebar and Controls settings
are also local preferences; they do not change another participant's shared view.

Cards keep completed work collapsed beneath active lanes. Specs, Decisions and
History keep the record index on the left and the overview dashboard on the
right. Selecting a record opens its details in that right panel, including source,
diffs and historical maps; Back restores the overview dashboard. On narrow screens, the detail panel follows
the index. Back returns to the filtered list and restores its selected row.

The map cards show each surface's recorded description and mapped-file count.
**Explore** opens nested components. Edges name the relationship and its check
state; proposed edges are dashed, and passed/failed states retain text labels.
Breadcrumbs and zoom/fit controls occupy separate bars outside the canvas.

The selection panel links directly to mapped source, related surfaces and
historical views. Long file paths stay intact in horizontally scrollable lists.
Commit and decision details use an article layout with paragraphs, section
labels and lists; **Original record** preserves the verbatim source text.

## Surface Engineering experiment

The Experiment view is a research tool. Its coverage measures are exploratory
signals, not defect rates or automatic architecture advice.

**BotBoard event audit.** The first panel counts accepted, durable board
transitions for the current project. Each newer transition has a canonical
`event_kind`; Studio classifies older records from their stored request. It
also shows current agent model declarations, the board revision scanned, facts
that can be derived from Git, and event categories the protocol cannot prove.
Rejected guards or pushes, check duration, an escaped defect and an
unrecorded human intervention remain unavailable. Studio does not turn them
into board events.

**Clone and analyze.** Enter an HTTPS GitHub URL such as
`https://github.com/astral-sh/uv` and select **Clone and analyze**. Studio
accepts only `github.com/owner/repository` URLs, clones the repository with
its full history into the operating system's temporary directory, and reads
the default branch's first-parent timeline. It does not build or execute the
clone. The repository is identified in the report by its inspected HEAD.

The first analysis uses tracked source files with supported source or Cargo
manifest extensions. If `.botboard/project.json` declares modules, Studio uses
that file map as the boundary set; otherwise it uses Cargo package manifests,
then top-level directories. It excludes `target`, `vendor`, `.git`, `node_modules`
and `generated` paths; commits with more than 40 selected source paths; and
commit subjects beginning with formatting, generated, vendor or rename labels.
The panel gives the sample counts and each exclusion count so these choices can
be reviewed.

Studio treats a pair as strongly linked when it changed together at least
three times before the holdout. The boundary gap is the share of classified
strong pairs that cross a declared BotBoard module, Cargo package or directory boundary.
BotBoard module maps do not declare dependencies, so that baseline treats
files in different modules as separate groups. Cargo uses direct dependency
keys; directory fallback treats top-level directories as groups.
The cutoff is six calendar months before the newest first-parent commit.
Earlier commits form the training period, and commits after the cutoff form
the holdout. Future co-change is a proxy for coordination demand, not a
measured conflict or defect.

The report compares held-out pair coverage and precision for three signals:
the historical co-change map, the busiest 10% of training files, and pairs
inside the same declared group or connected by a direct dependency. Candidate
counts differ, so the experiment does not declare a winner. The Cargo baseline
reads dependency keys in package manifests; target-specific dependency tables
may be missed. A separate “possible repair” summary counts holdout commit subjects
that start with `fix`, `revert` or `bugfix`; those labels are only a heuristic.

These are evidence for experiments, not direct outcomes: co-change prediction
and cross-boundary coupling identify places to investigate H4, but they do not
count refused claims or merge conflicts. Fix/revert subjects are an H6
repair-label proxy, not proof of rework. Studio does not currently estimate
H1, H2, H5, H7, H9 or H10 from arbitrary repository clones.

The boundary rate uses only strong pairs whose two files both belong to a
selected group. The report shows the count of classified and unmapped pairs;
it marks the rating unavailable when no pair can be classified.

The report also lists the most repeated training pairs. These make the signal
inspectable: a pair that repeatedly crosses a selected boundary may reveal a
missing shared contract, an intentionally coordinated seam or an inaccurate
module map. Studio reports the pair and boundary classification without
choosing among those explanations. Boundary coverage is shown separately;
unmapped files do not count as either inside or across a boundary.

**Change locality (H3 proxy).** Studio classifies each training and six-month
holdout source commit against the selected groups. A commit is local when all
its selected source files map to one group, cross-boundary when they map to
multiple groups, and unmapped when any selected file has no group. The local
share uses only classified commits. Since a public repository clone has no
BotBoard card-to-commit relation, commits proxy for finished cards here; this
does not establish card scope compliance. BotBoard projects can measure the
exact H3 card metric from card modules, file maps and source diffs in a future
experiment view.

The surface coverage panel applies BotBoard's five surface classes to this
evidence. Git co-change informs topology; directory-based boundaries are
inferred, while declared module and Cargo package boundaries are observed.
File pairs are only a proxy for
shared things. Cargo dependency edges show package structure, not typed values
or contracts. Git history cannot establish project culture or identify
cross-cutting aspects such as authorization and logging. A matching board stream
adds accepted workflow events, but does not prove that project conventions were
followed. “Unmeasured” is an explicit evidence gap, not a zero score.

Studio keeps analyzed repository snapshots in a browser-local project list and
compares three separate ratings: cross-boundary coupling, co-change signal
against the busy-file baseline, and sample support. These ratings do not combine
into a project-quality grade. The UI shows the thresholds and underlying values.
For a clone, Studio also checks remote refs for a BotBoard board whose source
identity exists in that repository history. Matching board refs contribute
accepted event-kind counts and model declaration counts. A repository without
such a ref reports those observables as unavailable; source commits are not
presented as BotBoard events.

Studio separately counts valid `ci.break.v1` messages by break kind. These are
explicit reports made with `bb ci break`; they are not automatic counts of
rejected commands, guards or pushes. `message.sent` still counts the underlying
durable board transition.

Studio keeps clones under its temporary cache. Repeating a repository URL
reuses that local snapshot; the report names its HEAD so results can be
reproduced. Ordinary analysis does not update remote refs.
Use **Fetch latest and compare** on a selected report to fetch `origin` in the
temporary clone and analyze the latest default-branch head. The earlier head
stays in the browser's comparison list; source files are not reset or built.

### First steps

**Clause: STUDIO-START-1.** A freshly initialized project opens its board even
before the scaffold is committed. Click **Cards** to find **Add login**.
After committing the map, turn on **Controls** and choose **New card** to
create work in the browser; fill in its title, ID, module and acceptance.
The **Coordinator offline** label is normal until you explicitly configure a
coordinator. It does not prevent browsing or creating cards.
The schematic shows a prompt until you commit the map:

```sh
git add .botboard AGENTS.md
git commit -m "Configure BotBoard"
```

If Git asks for an identity, set your `user.name` and `user.email` for this
repository, then repeat the commit. Studio refreshes automatically. Its first
schematic has one **project** module; it does not infer an architecture from
your source. Add your own modules and files in `.botboard/project.json`, run
`bb project configure` before claiming work against the new map, and commit
the map to update the schematic. Source previews and history use committed files.

The local exclude entries above keep Studio's session token and log out of
source commits. For an existing project, add them before the first launch too.

### Stop or restart

Closing the browser tab does not stop Studio. On macOS, identify its listener:

```sh
lsof -nP -iTCP:7340 -sTCP:LISTEN
```

Stop the displayed Studio process with `kill PID`, replacing `PID` with its
process ID. Use the port you selected if different. Then run `bb studio` again.
Only one Studio process can use a given project at a time; stop it before
changing that project's port.

## Project maps and nested schematics

`.botboard/project.json` is the canonical ownership map. Its modules define the top-level surfaces; optional `studio.json` in `.botboard/` adds a hierarchical schematic. A module root may declare child nodes, with each node referencing files, interfaces, edges and optional further children. Selecting a child drills into that subsystem while the breadcrumb returns to its parent. File paths must belong to the module, but several child nodes may reference the same file. These are logical views, not additional ownership claims.

Projects can describe software modules, services, infrastructure layers, data flows or other systems: nodes are named parts, edges are relationships, files are optional source links, and interfaces describe the boundary. A schematic may be absent; Studio then offers the project's mapped modules as its starting surfaces. Legacy `surfaces.json` remains readable for existing projects.

For example, if the `project` module in `.botboard/project.json` owns
`src/api.ml`, `src/api.mli` and `src/store.ml`, this is a complete
`.botboard/studio.json`:

```json
{
  "format": 1,
  "checks": {
    "api": ["dune", "runtest"],
    "api-store": {
      "argv": ["./test/run", "contracts"],
      "cwd": ".",
      "clock": "push",
      "kind": "contract",
      "summary": "Fast contract check across the API -> Storage boundary",
      "timeout_seconds": 180,
      "mode": "archive"
    },
    "api-ui-e2e": {
      "argv": ["node", "test/browser.mjs"],
      "clock": "full",
      "auto": false,
      "kind": "ui",
      "summary": "Full browser UI flow (manual / on-demand)",
      "timeout_seconds": 300
    }
  },
  "nodes": [
    {
      "id": "project/api",
      "module": "project",
      "parent": "project",
      "name": "API",
      "summary": "Accept requests and call storage",
      "files": ["src/api.ml", "src/api.mli"],
      "interfaces": ["src/api.mli"],
      "checks": ["api"],
      "clauses": ["API-1"]
    },
    {
      "id": "project/store",
      "module": "project",
      "parent": "project",
      "name": "Storage",
      "files": ["src/store.ml"]
    }
  ],
  "edges": [
    {
      "id": "api-store",
      "from": "project/api",
      "to": "project/store",
      "name": "Persists requests",
      "summary": "API calls the storage boundary",
      "kind": "sync",
      "checks": ["api-store", "api-ui-e2e"]
    }
  ]
}
```

`format: 1` and the `nodes` array are required; `edges` defaults to an empty
array and `checks` defaults to an empty object. Each node requires an `id`; a
non-root node also needs a `parent` in the same module. `module` defaults to
the part of the ID before `/`. Names and summaries are optional; `files`,
`interfaces`, `checks` and `clauses` default to empty arrays. Module roots are
created automatically and include all mapped files; declaring a root customizes
its labels, not its file ownership.
Each edge requires a unique `id`, `from` and `to`; both endpoints must exist.
Its `name`, `summary`, `kind` (`"sync"`, `"async"`, `"ui"`, `"aspect"`, or `"data"`),
`checks` and `risks` are optional. Studio renders distinct crossing strokes and
badges per `kind`, displays dimmed clickable external boundary ports when zoomed
into a subsystem, and offers a left-to-right `flow` map arrangement alongside
`grid`, `tiers`, `verticals`, `aspects`, and `weight`. Both nodes and edges
may declare `risks` (a list of perceived boundary failure modes or assumptions);
Studio renders risk pills directly on the map and flags any surface with
perceived risks and zero boundary checks as unguarded.

The optional top-level `checks` object maps check names referenced by nodes or
edges to executable commands (either a non-empty `argv` string array, or an
object with `argv`, optional relative `cwd`, optional `timeout_seconds` from
1 to 600 defaulting to 120, optional `mode`: `"archive"` default to run
against an isolated `git archive` of `HEAD` or `"worktree"` to run in a clean
working tree verified before and after execution, and optional layer metadata:
`clock`: `"push"` default / `"trunk"` / `"full"`, `auto`: boolean defaulting
to `true` for `"push"` and `false` for `"trunk"`/`"full"`, `kind`: `"contract"`
/ `"relation"` / `"ui"` / `"integration"` / `"promise"` / `"mutation"`, and
`summary`).

Turn on **Controls** in Studio to run checks by layer: **Run auto** runs only
the fast automatic layer on the selected edge or node; **Run all layers** or
per-check **Run** buttons trigger slower manual/UI/integration checks on
demand; and **Exercise boundaries** on a node runs the automatic boundary
checks across that node and every edge touching it (or pass `query` as `auto`,
`all`, `boundaries`, `boundaries:all`, `clock:push|trunk|full`, or an exact
check name via MCP `run_here`). While a check runs, Studio streams live output
chunks and records wall-clock `durationMs`; local results persist per exact
commit in git-excluded `.studio-cache.json` across restarts. Click **Enable
board recording** (or call MCP `enable_recording`) to register agent `studio`
and claim the standing `exercise` card so check results also record durably on
the board; evidence recorded by any card for `HEAD` via `bb check run` is
projected onto matching edges and nodes automatically.

Node IDs are unique. Child nodes may share file references within the same module;
the module root remains the full inventory. A file still has exactly one owning
module in `project.json`.
Parents cannot form cycles or cross modules. Unknown fields are rejected.
Commit both map files to make the new schematic visible.

### A single-file UF schematic

If module `contracts` owns `functions.ml`, both logical groups can reference it:

```json
{
  "format": 1,
  "nodes": [
    {"id": "contracts/planning", "parent": "contracts", "name": "Planning",
     "summary": "Plan and validate flights", "files": ["functions.ml"]},
    {"id": "contracts/telemetry", "parent": "contracts", "name": "Telemetry",
     "summary": "Record flight observations", "files": ["functions.ml"]}
  ],
  "edges": [
    {"id": "planning-telemetry", "from": "contracts/planning",
     "to": "contracts/telemetry", "name": "Records observations"}
  ]
}
```

The views open the same source file. Their names and summaries explain the
logical boundaries; they do not create symbol-level ownership or separate locks.

### Validate before committing

Run `bb project configure` to validate the working-copy schematic alongside
the project map. Explicit register/configure paths check `studio.json` beside
the map you supply. Fix errors before staging, then run `bb guard PROJECT AGENT`
to check the actual indexed schematic and indexed project map. An unstaged repair
does not hide invalid staged bytes. Neither check changes your source or index;
failed configuration leaves the board unchanged.

For example, an unmapped reference reports
`Node contracts/planning: file "missing.ml" is not mapped to module "contracts"`.
Unknown parents and edge endpoints name the affected node or edge as well.

If invalid data reaches Studio through a commit that bypassed these checks, a
persistent **Schematic needs attention** banner explains the rejection. The
derived folder view is explicitly labelled as a fallback: custom relationships
were not loaded. Correct and commit the map to restore the schematic. This
banner stays visible alongside connection or command errors.

## MCP connection

Studio serves its local MCP endpoint at `/mcp` on the same loopback host and port as the web UI. The tool catalog is generated into the packaged static assets at build time, so an installed server does not run Node to answer MCP requests. It listens only on loopback. The server creates a private `.studio-token` in the project root; MCP clients must send it as `Authorization: Bearer <token>`.

The UI and MCP server share project context. UI actions such as opening a schematic node or selecting a card are available as context for follow-up requests; MCP actions can navigate, search, inspect and update the same project view.

## Request limits

**Clause: STUDIO-HTTP-1.** UI commands accept at most 16 KiB and MCP requests
at most 1 MiB. Both count incoming chunks and return HTTP 413 as soon as the
budget is exceeded, without waiting for the rest of the body. Body reads
have a 30-second deadline and return HTTP 408 on expiry. These are body limits,
not caps on connections, headers or work performed by an accepted command.
Authorization and origin checks can reject a request before reading its body;
an unauthorized oversized UI command therefore returns 403 rather than 413.
Exercise body-limit checks with valid credentials or the required same-origin
UI headers. Error precedence is not identical across the UI and MCP routes.

## Voice acknowledgements and follow-up reviews

**Clause: STUDIO-VOICE-1.** A voice action must return a concise acknowledgement without waiting for detail that can arrive later. For a Universal Functions Durable or Workflow call, the returned `run_id` is the stable follow-up reference. The voice client stages a pending review with that ID, title, short summary and the selected Studio context. It can later update the same review with a ready or failed state and detail from `uf status`; it must not create another row for the same run.

Studio exposes the review stack as **Reviews** in its shared view. Selecting an entry opens its full detail and context. `pending` may advance to `ready` or `failed`; a terminal state cannot regress. Repeating the same state and content is idempotent. The stack is local Studio session state, bounded to 32 entries; UF's durable run remains the source of truth after a Studio restart, and the review can be restaged by run ID. Every update uses the current Studio revision and a stable request ID. A stale update is rejected for readback before retry.

Retain the UF operation name alongside its `run_id`. Resume the same MCP operation with `{"run_id":"..."}` to retrieve its typed outcome without shell access or resubmitting business input. Keep the Studio review pending while UF returns `pending`; when UF returns a terminal outcome, write its summary and evidence into the same review. `uf status <run_id>` and authenticated `GET /runs/<run_id>` remain available for generic status inspection.

**Clause: STUDIO-VOICE-2.** The spoken acknowledgement is the fast path. Follow-up status and explanation are placed in the review stack and never delay the initial response. A failed or expired UF run is visible as a failed review with its diagnostic detail.

## Build and acceptance

For source development, run `npm ci && npm run build` in `bin/studio`, then
`dune build --root . server/main.exe`. Start `_build/default/server/main.exe`
with `--root` pointing to the project and `--assets` pointing to the absolute
`bin/studio/dist` path. The supported installed launcher is `bb studio`.
Connect MCP clients directly to the authenticated `/mcp` endpoint; no Node
forwarder, background-service installer or coordinator daemon is shipped.

See [install.md](install.md) for source prerequisites and installer behavior. `ci/release.sh pack OUT` builds the client and server, packages both with `bb`, and writes a SHA-256 sidecar. `python3 test/install.py PACKAGE.tar.gz` verifies installer failure boundaries, the bundled MCP catalog and the packaged server against fresh event commerce, Kubernetes control plane and compiler pipeline project maps.
