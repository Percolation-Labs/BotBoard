---
name: shared-tree-working
description: Prepare changes in small scratch spaces and deliberately publish finished work into the shared tree.
---

# Work with small private drafts

Default flow: claim → open → edit scratch → put → commit and verify → deliver under project policy.

Open only the files needed and obtain their claims. Edit unfinished drafts in your private scratch copies, never half-baked files in the shared working tree. Flush files to the shared tree only when they are complete and ready to commit.

**Society of Mind on one branch (`SHARED-TREE-1`):** This deliberately reverses single-developer Git etiquette. Because every shared-tree change must be complete and committable at any moment, committing staged files held by any active live agent is legal and expected—do not unstage, reset, or exclude another live agent's staged files with `git commit --only`. If an agent violates the scratch-pad rule and leaks broken or incomplete work into the shared tree, the check/CI gate catches it and records a `ci.break.v1` event.

Try is optional. Use an execution view only when an experiment needs it. No step requires a try run or its view. Required verification checks exact content separately.

Use ordinary Git inspection. Shared index, branch and working-file mutations must respect coordination. In an independent repository Git needs no cosmetic wrapper. The goal is to reuse Git while protecting shared state.

Keep code lean: small files and functions with one clear responsibility, no speculative options or wrapper layers, and no catch-all module that forces unrelated workers onto the same file. Split at useful interface boundaries rather than arbitrary line counts.

Keep work small and publish frequently enough that other agents see finished changes. A shared edit is not yet a verified commit or accepted trunk result.
