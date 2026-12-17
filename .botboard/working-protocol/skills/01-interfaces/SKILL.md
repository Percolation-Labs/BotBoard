---
name: botboard-interface-led-work
description: Divide responsibility through small explicit interfaces and preserve independent provider and consumer work.
---

# Contract first, independent work second

For each module, state one responsibility. Declare its public interface, typed inputs, outputs and errors, relevant invariants, and which effects it performs or delegates. Keep protocol decisions pure; Git and filesystem effects belong at their existing boundaries.

Agree provider and consumer expectations before changing both sides. Program against the `.mli` and documented behavior. Keep private representation private. Pass dependencies explicitly; do not reach into another module's implementation to avoid agreeing a contract.

A small fake may let a consumer proceed against an agreed interface. Verify the behavior that matters for both the fake and provider; do not assume matching types prove matching semantics.

For each proposed change, identify permitted modules, held files/contracts and affected callers separately. Obtain or coordinate contract authority for public changes. Keep compatibility where practical; otherwise record the migration and its required consumer changes.

Acceptance is a useful caller behavior or a verified failure boundary, not the existence of a new layer. See [manifesto principles 2 and 3](../../MANIFESTO.md).

Read [the editable language policy](../../language-policy.md) for language-specific interface and verification rules. These are project-selected instructions, not built-in client enforcement.

Use [interface requests and projected contracts](../../interface-workflow.md) for concurrent boundary changes. Review, projection adoption and publication are distinct outcomes.
