# Shared-tree v0 work

Read the registered project map, pinned policy and [editable language policy](../language-policy.md). Use the existing shared tree; no per-agent worktrees. Program against small explicit interfaces. Keep files and functions short and finish one coherent outcome at a time.

Start or resume with `bb agent guide <project> <agent>`. Read the manifest at the
reported pinned bundle and follow its entrypoints for the surface you are changing.
Use the briefing's card acceptance, file scope and exact attempt IDs; refresh after
coordination changes. Its recent messages are history, not an approval queue.
Project-specific choices stay in these editable policies, not in the client.

Claim a card before coordinating edits and acquire exact files/contracts. Claims are cooperative records, not filesystem locks. Do not stage, reset or overwrite another worker's changes. Use standard Git for source commits and transport. Record verification only after actually running the named check against the exact commit; skipped is never passed.

Before hand-back, put every unique draft needed for recovery into the explicit scratch directory. V0 captures only that directory and committed HEAD, not arbitrary dirty files. Preserve scratch after an uncertain result and retry with the same operation ID. The next holder restores to a new private directory and reconciles against current shared files. No automatic expiry, takeover, put or shared-file restore exists in v0.

For simultaneous interface changes, follow [interface requests and projected contracts](../interface-workflow.md). Keep consumer work parallel while the current contract holder reviews and publishes the shared boundary.

Use lowercase filenames for new project files, policies, documentation and generated artifacts. Do not introduce all-caps filenames.

Read [the full surface-engineering classification](../surface-policy.md): culture, topology, shared things, typed flows, aspects and private detail. A module DAG is only one view.

Follow [spec commits and ADR delivery](../delivery-policy.md). Preserve clauses, decisions and observed acceptance in Git/PRs; update module contracts rather than adding review reports.
