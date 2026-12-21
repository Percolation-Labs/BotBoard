---
name: botboard-lean-delivery
description: Make small inspectable changes, verify meaningful contracts and leave work recoverable.
---

# Deliver one coherent outcome

Make the smallest change that satisfies the acceptance, check what it affects and leave the work easy to continue.

## Keep the change small

Implement the smallest change that satisfies the acceptance. Reuse Git and existing interfaces.

- Avoid speculative settings, wrapper layers, catch-all helpers and duplicated protocol decisions.
- Split large files at responsibility boundaries; review the manifesto's size triggers without gaming line counts.

## Publish deliberately

Keep edits private until coherent, then publish deliberately. Try is optional and creates no requirement for downstream work. Be precise about local drafts, shared edits, verified commits and accepted delivery.

## Check what matters

Check the affected contracts and real failure paths. Run relevant checks once, broadening when new evidence warrants it. Do not add tests that merely restate a trivial implementation or advertise unimplemented guarantees.

## Hand over

Before handing work over, explain the current outcome, changed surface, evidence and remaining uncertainty. Preserve unique drafts and bases.

Once implemented, use the board's release transition (`bb card release`, which checkpoints); until then describe actual local state honestly.

## Leave less to reconstruct

Update the interface, protocol draft and example when the change affects them. Remove obsolete paths. Leave the next agent less to reconstruct than you had to reconstruct.

Follow [spec commits and ADR delivery](../../delivery-policy.md). Preserve clauses, decisions and observed acceptance in Git/PRs; update module contracts rather than adding review reports.
