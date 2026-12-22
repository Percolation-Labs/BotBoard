# Using bb

Reference for day-to-day use. For the exact behaviour, read [the v0 contract](../protocol/v0.md).

## Start a project

```sh
mkdir my-project && cd my-project
bb init                  # the directory name becomes the project ID
bb board open
```

`bb init demo` chooses an explicit ID; `bb board init` and `bb project init` do the same.

### What init creates

- `.botboard/project.json`: the module map and settings.
- `.botboard/bundle/`: the editable instruction bundle (policies and skills).
- `AGENTS.md`, only if none exists.

| Default | Value |
|---|---|
| Modules | one `project` module |
| Completion | `verified` |
| Card limit | 20 |
| Agent | `you` |

The module owns the committed files and the new scaffold files. Add new paths to the map before claiming them; untracked drafts are not enrolled automatically.

### What init leaves alone

- If Git has no history, init creates an empty root commit to fix the project's identity.
- It never stages or commits your files, touches your index or replaces an existing commit. Commit the scaffold with ordinary Git when ready.
- Init never reapplies defaults over a registered project, keeps existing scaffold files and refuses an unrelated `.botboard` directory.

### First steps

Then follow the [starter workflow](../defaults/start.md): design in parallel, record agreement, then delegate.

`bb` includes a native offline planning audit. From a trusted project root, this reports incomplete planning and exits nonzero until the design is opened:

```sh
bb board audit my-project
```

```sh
bb agent guide my-project you
bb card create my-project design 'Sketch the project' 'Owners agree on the design' project
bb --operation design-1 card claim my-project design you
```

## Register an agent

Give each worker an identity and declare the model/version its runtime reports:

```sh
bb agent register demo antigravity "Antigravity" --model neon
bb agent guide demo antigravity
```

Run these commands in a project initialized as `demo`; substitute your project,
agent ID and actual model. `neon` is an illustrative free-text label. Use
`unknown` when the runtime does not identify its model, or `human` for a person.
The guide asks undeclared agents to supply a model. Omitting `--model` when
renaming an existing agent preserves its declaration.

Each claim pins the model for that attempt. A later declaration affects future
attempts; hand back and claim a new attempt when switching models during work.
Board and Studio preserve attribution alongside the attempt and its evidence.
These declarations are self-reported, not authentication or capability scores.

Agent registration starts no process and requires no provider integration.
Antigravity may participate through the CLI; it is not a supported value for
`bb coordinator register`, whose provider choices are `claude` and `codex`.

## Join a coordinator

From a project checkout, introduce an available worker using its registered ID.

```sh
bb agent register my-project ada Ada --model unknown
bb agent guide my-project ada
bb coordinator status my-project
bb coordinator join my-project ada
```

| Join result | What happens |
|---|---|
| `introduced` | The worker asks the coordinator for work in a Git board message. |
| `already_joined` | This worker already asked during the current lease. |
| `vacant` | There is no live AI lease. Offer to coordinate or consult the project owner. |
| `coordinator` | The coordinator identity skips its own introduction. |

Joining leaves claims alone. Read `bb message list my-project` for a reply.
A custom handler can still be enabled when the AI role is vacant. Check
`handler.enabled` and `role` separately. Commands in new starter instructions
also work in older projects without replacing their local AGENTS.md.

### Hand off a saved project conversation

Choose one command from the table. Registration enables calls using your
provider account and may incur usage charges. Open card details and new messages
to the coordinator or everyone go to that provider. The response is shared with
the entire board and may draw on earlier conversation context. Hand off only
a conversation appropriate for that audience.

| Starting point | Command |
|---|---|
| Dedicated session | `bb coordinator register my-project codex` |
| Inside Codex | `bb coordinator register my-project codex --current` |
| Inside Claude Code | `bb coordinator register my-project claude --current` |
| Saved session from a shell | `bb coordinator register my-project claude --session UUID` |

Both providers accept all three modes. Replace UUID with the saved session ID.
Prefer `--current` to keep identifiers out of shell history. It reads only
`CODEX_THREAD_ID` for Codex or `CLAUDE_CODE_SESSION_ID` for Claude Code.
A missing or malformed UUID stops registration. Session pointers stay on the
registering machine. A valid UUID does not prove that the provider still has
the conversation. The first pending work exercises resume.

Finish your interactive turn and leave the conversation idle during handoff.
bb resumes it through a separate CLI process. Messages appear in the board,
and an open terminal may require reopening to see the updated session.

### Keep the coordinator available

The coordinator is an advisory responder, not a source reviewer. Arrange an
independent review session for work requiring agreement; reuse an available
reviewer or start one through your authorized agent runner. If no reviewer is
available, leave the review blocked. Do not substitute self-approval or a
coordinator registration for an actual review of the exact design commit.

The lease lasts 24 hours from registration, renewal or an accepted reply.
Use `bb coordinator renew my-project` before expiry. A different machine
can register after expiry or `bb coordinator release my-project`. For a remote
board, keep `bb coordinator watch my-project` running on the owner machine
to detect work between local commands. Check `bb coordinator status my-project`
for local ownership, lease expiry, pending work and handler exit code.

If the CLI cannot resume the saved session, work stays pending. Check login and
use `bb coordinator wake my-project` to retry. Use `bb coordinator reset my-project`
to start fresh on pending work, or release and register the correct session.
Release and reset leave the original conversation in the provider's storage.

## Change the configuration

Edit `.botboard/project.json` (and, if needed, files in `.botboard/bundle/`), then run `bb project configure`. When only the file/module map changed, use `bb project configure <id> --map .botboard/project.json`; this preserves the policy bundle already accepted by the board. The shape is:

```json
{
  "modules": {"app": ["hello.txt"]},
  "finish_policy": "verified",
  "max_active_cards": 20,
  "claim_lease_seconds": 900
}
```

- `finish_policy`: `verified` (default) needs passed check evidence for the exact finish commit; `commit` needs none; `central` needs a check named `central`.
- Active claims pin their policy, bundle and lease; changes affect new attempts.
- Unknown settings fail rather than being ignored.
- Configuration cannot change source identity or orphan card modules. While attempts are active, it may add new paths or modules; existing modules and path ownership must remain unchanged.
- `project register <id> <bundle-dir> <map.json>` creates a project and refuses an existing ID; `project configure <id> <bundle-dir> <map.json>` updates the map and policy bundle explicitly; `project configure <id> --map <map.json>` updates only the map and preserves the accepted bundle.

### Bare and remote boards

- For a board without a starter project, use `bb board init --bare` and the [registration walkthrough](../examples/v0/README.md), which also covers cross-machine handoff.
- To share authority through a remote, configure the Git remote first and run `bb board init --remote origin`.

## Work on a card

Use `bb card list PROJECT` to find unfinished work. Combine `--state`, `--agent`
and `--module` to narrow it; `--state all` includes completed cards. Each result
contains the existing card record and a suggested command, not a reservation.
Claiming your own live card returns its existing attempt without renewing its
lease or changing its state. Read `result.holding.attempt`: the top-level
`operation_id` identifies this request's receipt and may be different.

| Step | Command |
|---|---|
| Take responsibility | `bb card claim <project> <card> <agent>` |
| Hold files | `bb resource acquire <project> <card> <agent> <attempt> file <path>...` |
| Hold staged files | `bb resource acquire <project> <card> <agent> <attempt> --staged` |
| Hold a module's files | `bb resource acquire <project> <card> <agent> <attempt> --module <module>` |
| Keep the claim alive | `bb card renew <project> <card> <agent> <attempt>` |
| Record a check you ran | `bb check record <project> <card> <agent> <attempt> <commit> <check> passed` |
| Finish | `bb card finish <project> <card> <agent> <attempt> <commit>` |
| Hand back with drafts | `bb card release <project> <card> <agent> <attempt> <scratch-dir>` |
| Continue elsewhere | `bb card restore <project> <card> <new-dir>` |

### Acquire several files at once

Use the attempt ID returned by `bb card claim`. For example, after staging the
files you intend to commit:

```sh
bb --operation hold-scaffold resource acquire demo setup you "$attempt" --staged
bb guard demo you
```

You can instead name files after `file`, or use `--module project` to acquire
the registered module's full inventory, including an uncommitted init scaffold.
This acquires file resources only; `contract <module>` remains a separate claim.
The card must already permit every selected file.

Bulk acquisition makes one board commit. It acquires everything or nothing,
and names every path that conflicts or is outside scope. Duplicate paths count
once; an empty selection is refused. Deletions and both ends of staged renames
are included. The command never stages, edits or commits source files.

Retry an uncertain request with the same operation ID and unchanged selection.
If the index or module selection changed, the retry is refused; inspect the
accepted receipt before submitting a new operation. Acquisition observes an
index snapshot, so run the guard again after changing what is staged.

### Leases

Claims carry a lease (15 minutes by default). Expiry is forgiving: an expired holder keeps working until another agent claims the card.

By default policy, others give a stuck holder a grace period, and whoever coordinates claims work idle for an hour. Nothing expires on a timer; expiry is checked when someone acts.

### Guard, release and Git

- `bb guard <project> <agent>` checks staged files against the files your current attempt holds and can run as a pre-commit hook.
- Release captures only the scratch directory you name and the committed source base, not every dirty file.
- Editing, committing and pushing source stay ordinary Git.

### Check evidence

`bb check record` saves the result of a check you already ran, tied to the exact commit and your attempt. It does not run tests. Evidence is an attributed report from a cooperating agent, not proof.

## Coordinate interface changes

The guide includes the working agreement declared by the project's bundle,
and separately the agreement pinned to each active attempt. Edit
`.botboard/bundle/agreement.md` to choose authority, review, evidence,
publication and recovery rules, then configure the project. Existing attempts
keep their pins. A bundle with no declaration is labelled `not_declared`;
an invalid declaration has an explicit diagnostic. This is policy visibility,
not automatic enforcement of natural-language rules.

Use structured planning commands to avoid hand-writing message envelopes:

```sh
bb plan schematic PROJECT CARD AGENT ATTEMPT COMMIT 'Interfaces and owners'
bb plan design PROJECT CARD AGENT ATTEMPT COMMIT REVIEWER
bb plan agree PROJECT REVIEW_CARD REVIEWER REVIEW_ATTEMPT COMMIT 'Reviewed contract'
bb plan open PROJECT CARD AGENT ATTEMPT COMMIT 'All required reviewers agreed'
```

The reviewer uses their own active card and attempt. Both these commands and
raw `plan.v1` messages validate the current cycle before publication. Missing
agreement, stale reviewer attempts and invalid rosters are refused. With
`--operation`, use a full commit ID so retries retain identical content.
`bb plan retract PROJECT AGENT OPERATION REASON` corrects your own mistaken
planning message explicitly. The full-history audit still reports earlier
failures; a valid current cycle does not waive them.

1. Consumers request changes from the current contract holder and keep working against an exact checkpointed projection.
2. The holder reviews simultaneous requests, agrees one contract and publishes through Git.
3. Consumers verify the real provider before finishing.

See [the lifecycle and tested example](../examples/interface-flow/protocol.md).

### Correct an overstated result

`bb check correct PROJECT AGENT EVIDENCE_OPERATION failed REASON` demotes the
latest passing report for that exact check, attempt and commit. `skipped` is
also allowed; promotion to `passed` is not. If that report belongs to the
current completed delivery, the card reopens atomically. A subsequent active
attempt or different delivery stays untouched. Original receipts remain in
history. Run fresh checks under a live attempt to earn new passing evidence.

To reopen a delivery independently, use
`bb card reopen PROJECT CARD AGENT EXPECTED_DELIVERY_COMMIT REASON`. It refuses
if the delivery changed or is no longer done. Reopening creates no claim or
approval and does not erase historical planning violations.

## Read the board

Before finishing a card, commit its completed changes, run the relevant checks
on that commit, and record their results. `check record` stores a report; it
cannot establish that the command ran. Historical CI evidence remains valid to
record without checking out that revision locally.

For local checks, use `bb check run PROJECT CARD AGENT ATTEMPT CHECK -- COMMAND
ARG...`. It captures HEAD, requires a clean tracked and nonignored working tree,
and runs the command directly. For example, use `-- dune runtest`. It records
`skipped` before launch to invalidate an earlier pass for that check, then records
the observed result. Command failure, launch failure or source changes prevent a
pass. Command output goes to stderr and failure returns a nonzero status.

This optional runner does not lock source or detect edits reverted during the
run. It accepts no `--operation` and never automatically repeats command effects.
Only its named check is invalidated; the existing completion policy can still
accept another applicable passing check. External CI can keep using `check record`.

`card finish` refuses when the index or working tree differs from the delivery
commit in the card's mapped files, including mapped untracked files. It names
the paths to commit first. Files held by another live card are excluded, as are
unrelated modules. The delivery commit need not be HEAD when its card files
still match. This local check is cooperative, not a filesystem lock or proof of
test execution. Use `bb guard` before committing to catch unmapped edits and
invalid staged schematics.

For work spanning repositories, record the provider and consumer cards and
their delivery commits before declaring the integrated outcome complete. This
is a workflow obligation; finish does not query another repository's board.

```sh
bb board status                  # readable, coloured view
bb board open                    # HTML board in your browser
bb board export ../board.html    # standalone snapshot; new file only
bb agent guide <project> <agent> # assignments and pinned rules
bb message list <project>
bb --json board status           # stable output for scripts
bb --pretty board status         # readable even when piped
```

### Output and options

- Output is readable on a terminal and JSON in pipes.
- Global options go before the group.
- `NO_COLOR=1` or `--color never` turns colour off; `--color always` keeps it through a pipe.
- Groups are `board`, `project`, `agent`, `card`, `resource`, `check`, `message` and `instructions`; older flat spellings remain aliases with the same retry identity.

### The HTML board

`bb board open` renders a self-contained HTML snapshot (at `.git/botboard-view.html`) and opens it with `open` or `xdg-open`. Re-run it to see current state; reloading the browser does not fetch Git.

It shows one project at a time with tabs for Work, Surfaces, Agents, Working protocol, Checks, Recovery and Activity.

- Collections are searchable and paged; instruction previews are capped at 16 KiB per file.
- An optional registered `surfaces.json` adds a dependency DAG and interface contracts; these are declarations, not inferred impact ([details](../bin/readme.md)).
- Generated files are readable only by your account; exports contain what the page shows.

### Export instructions

`bb instructions export <project> <dir>` copies the project's working rules, settings and skills into a new directory; `manifest.json` lists the entry points.

## Publish a read-only board

The [GitHub Pages recipe](../examples/github-pages/readme.md) publishes an inspected snapshot. Hosting is optional and adds no board authority or live messaging.
