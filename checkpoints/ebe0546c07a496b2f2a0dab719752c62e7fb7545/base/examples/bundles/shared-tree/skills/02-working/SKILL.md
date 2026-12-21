---
name: shared-tree-working
description: Prepare changes in small scratch spaces and deliberately publish finished work into the shared tree.
---

# Work with small private drafts

Default flow: claim → open → edit scratch → put → commit and verify → deliver under project policy.

Open only the files needed and obtain their claims. Edit the scratch copies, not another worker's shared files. Publish finished edits deliberately, checking the current bases and authority first.

Try is optional. Use an execution view only when an experiment needs it. No step requires a try run or its view. Required verification checks exact content separately.

Use ordinary Git inspection. Shared index, branch and working-file mutations must respect coordination. In an independent repository Git needs no cosmetic wrapper. The goal is to reuse Git while protecting shared state.

Keep code lean: small files and functions with one clear responsibility, no speculative options or wrapper layers, and no catch-all module that forces unrelated workers onto the same file. Split at useful interface boundaries rather than arbitrary line counts.

Keep work small and publish frequently enough that other agents see finished changes. A shared edit is not yet a verified commit or accepted trunk result.
