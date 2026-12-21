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
