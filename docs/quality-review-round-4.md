# Fourth adversarial review

This pass examined Git transport configuration, authority selection and setup side effects. It extends the previous local fixes; nothing has been published or installed by this review.

## Reproduced defects

| Finding | Reproduction | Fix |
| --- | --- | --- |
| Board publication also publishes an unrelated tag | Create an annotated local tag pointing at a board ancestor, enable `push.followTags`, then send a board message. The tag appears on the remote although only a board update was requested. | Pass Git's `--no-follow-tags` on board pushes. Keep ordinary fast-forward publication. |
| Failed remote selection breaks the working connection | With a working remote selected, attempt initialization against another configured remote whose repository is missing. The command fails but saves the missing remote as the default, breaking subsequent status commands. | Select and validate the requested remote without persisting it. Save it only after board initialization or inspection succeeds. |
| Rejected source paths leave an invalid scaffold | Commit a filename containing a newline, which Git accepts but the v0 path contract rejects. Init writes `.botboard` and `AGENTS.md`, then refuses registration. | Validate the generated ownership paths before writing scaffold files. Preserve the source commit and index. |

Each defect was observed failing in a real disposable repository before its fix. `test/review_transport.py` retains these reproductions. A fourth test checks status with `fetch.prune` and `fetch.pruneTags` enabled: local tags survived before and after the changes, so no fetch change was made.

## Verification

- Full `dune runtest`: 32 Python test methods and the typed OCaml client test passed, including earlier remote-race, lost-response, snapshot-corruption and checkpoint-pruning cases.
- The four new transport/setup tests also passed in SHA-256 Git repositories.
- OCaml formatting and diff-whitespace checks passed.
- The new suite is wired into Dune and installed-client CI. Hosted CI and package installation were not run for these unpublished changes.
- No HTML presentation changed; browser evidence from the second pass was not rerun or represented as new evidence.

## Principles and limits

The fixes use one standard Git push flag, deferred configuration persistence, and earlier validation using the existing path contract. The Git adapter's narrow connection interface now accepts an optional remote override without mutating configuration. The client persists that selection only after successful board initialization. No new runtime module, dependency, worktree, server, lock or retry mechanism was introduced.

Initialization remains a sequence of effects, not an atomic transaction. If board initialization succeeds but later project setup fails, the accepted board and selected authority remain. Unsupported filenames are rejected under the existing v0 contract, not renamed or deleted. A separate successful project setup is still required.

All fixes from review rounds two through four remain together in the shared working tree. Prior recovery limits, especially already-pruned checkpoint objects, remain unchanged.
