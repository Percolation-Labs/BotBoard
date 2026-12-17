# Shared-tree v0 work

Read the registered project map and pinned policy. Use the existing shared tree; no per-agent worktrees. Program against small explicit interfaces. Keep files and functions short and finish one coherent outcome at a time.

Claim a card before coordinating edits and acquire exact files/contracts. Claims are cooperative records, not filesystem locks. Do not stage, reset or overwrite another worker's changes. Use standard Git for source commits and transport. Record verification only after actually running the named check against the exact commit; skipped is never passed.

Before hand-back, put every unique draft needed for recovery into the explicit scratch directory. V0 captures only that directory and committed HEAD, not arbitrary dirty files. Preserve scratch after an uncertain result and retry with the same operation ID. The next holder restores to a new private directory and reconciles against current shared files. No automatic expiry, takeover, put or shared-file restore exists in v0.
