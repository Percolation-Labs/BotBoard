# Client boundary

The client turns typed requests into prepared actions, pure decisions and guarded Git publication.

## Requests and responses

`Request.t` describes intent with named records and variants. `Client.execute` returns `Response.t`; `Client.snapshot` returns typed current state. CLI parsing lives in `Request.parse`. `Client.run` remains the compatibility adapter for normalized arguments and existing JSON consumers.

## Preparing and publishing

`Prepare` captures immutable inputs and resolves source commits before `Transition` makes a pure decision. `Action.t` contains those prepared inputs. The client validates the candidate state, writes it through `Store`, and reconciles publication against the accepted operation receipt.

## Compatibility and replay

The wire format, CLI spellings and request identity remain v0. `Request.arguments` retains their exact ordered representation for retry matching.

An accepted response keeps its original receipt payload as JSON: replay must return the historical result, not reinterpret it as current state. Read-side snapshots and message collections are typed.

### Example

```ocaml
open Botboard

let request = Request.Claim { project = "demo"; card = "greeting"; agent = "ada" }
let response = Client.execute ~operation:(Some "greeting-1") request
let state = (Client.snapshot ()).state
```

## Adapters

- `Guard` is the read-only commit-guard adapter: it reads one snapshot and the staged index, then applies the pure `Commit_guard.decide`.
- `Project_setup` is the CLI scaffold adapter, not a protocol transition. It uses the typed client and preserves existing files.

CLI/HTML presentation stays in `bin`; source editing, delivery and test execution remain external standard tools.

## Completion source check (FINISH-SOURCE-1)

Before accepting a new finish, compare the delivery commit with the index and
working tree for the card's registered module files. Include mapped untracked
files. Exclude files explicitly held by another live card so independent work in
a shared module can continue. Refuse differences with the affected paths and a
commit-first instruction. An older commit is acceptable when these files still
match; unrelated commits and edits do not invalidate delivery.

This is a local client check, not a filesystem lock or proof that a test ran.
Unmapped files remain the responsibility of project configuration and `bb guard`.
An accepted operation retry returns its receipt without checking today's tree.
Check reports remain attestations and may refer to historical CI commits.

## Recorded command execution (CHECK-RUN-1)

`bb check run PROJECT CARD AGENT ATTEMPT CHECK -- COMMAND ARG...` is an optional
local adapter. It captures HEAD and requires a clean tracked and nonignored
working tree before executing argv directly, without a shell. Existing build
outputs should be ignored by the project. This stricter check is optional in a
busy shared tree; external CI can still use `check record`.

After validating the current attempt, record `skipped` for that exact check and
commit to invalidate any earlier pass before launching. A zero exit records
`passed` only if HEAD and the source tree still match after execution. Nonzero
exit, launch failure or source drift records `failed` and returns a nonzero CLI
status. An interrupted runner leaves no valid earlier pass for this check.
Command output goes to stderr, leaving stdout for the ordinary result receipt.

Do not accept `--operation` for this adapter: repeating a command may repeat
external effects. Check execution is never retried automatically. It adds no
scheduler, sandbox, process lease or authenticated CI identity. Before/after
observations cannot detect an intervening edit that was subsequently reverted.
Runs are not serialized: concurrent runs of the same named check share its
evidence slot, and the latest report wins. Use distinct check names for
independent checks.
