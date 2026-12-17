# Third adversarial review

This pass reviewed protocol preparation, Git ref publication, bundle validation and CLI setup. It builds on the second review's uncommitted fixes. All changes remain local and unreleased.

## Reproduced and fixed

| Finding | Observed failure | Smallest corrective change |
| --- | --- | --- |
| Symbolic board refs bypass source isolation | A configured board alias targeting an unborn source branch lets board-only init create a board commit on that source branch. Injecting the alias just before publication reproduces the same failure. | Refuse symbolic board refs when connecting. Use Git's `update-ref --no-deref` for local publication, preserving compare-and-swap behavior and preventing a late alias from redirecting the write. |
| Checkpoint base can change after validation | Change HEAD to an unrelated root during scratch hashing. Hand-back succeeds with the unrelated tree as its base, even though the earlier source check validated another commit. | Pass the exact validated commit through `Capture.checkpoint ~base`. Capture resolves that immutable commit's tree instead of reading HEAD again. |
| Directory accepted as an instruction entrypoint | Change a bundle entrypoint from a file to its `skills` directory. Configure accepts it because `git show` also succeeds for a tree. | Require bundle settings and entrypoints to be Git blobs. Capture already rejects symlinks and special filesystem entries. |
| Invalid operation ID causes setup effects | Run init in a fresh directory with `--operation invalid/id`. It fails, but leaves Git metadata, source bootstrap and scaffold files behind. | Validate the supplied ID during CLI option parsing, before setup runs. |

The symbolic-ref reproduction uses an unborn source branch in a disposable test repository. It does not establish arbitrary overwriting of an existing unrelated source commit: normal compare-and-swap already rejects mismatched tips. The new protection closes alias redirection itself.

## Evidence

`test/review_protocol_edges.py` contains five tests, each observed failing before its corresponding fix and passing afterward. The two ref tests cover both preexisting aliases and replacement at the publication boundary. The checkpoint test deterministically moves HEAD during hashing, verifies the captured base remains the validated tree, and checks that the client leaves the independently moved HEAD alone.

The suite is part of `dune runtest` and installed-client CI. The full local suite passed: 28 Python test methods plus the typed OCaml client test, including existing race, lost-response, corruption, pruning and recovery cases. Both adversarial suites also passed with `GIT_DEFAULT_HASH=sha256` (10 tests). Formatting and diff-whitespace checks passed.

No board presentation changed in this pass, so the second review's browser evidence was not rerun or claimed as new evidence. Hosted CI, Homebrew and release installation were not run for these unpublished changes.

## Design constraints retained

- Standard Git objects, refs and compare-and-swap; no new storage, locks, broker or coordinator.
- One narrow capture-interface change; orchestration supplies the observation, the adapter performs capture.
- No development worktrees or duplicate checkouts. Independent Git state exists only in disposable tests.
- No automatic source edits, scratch cleanup, migration or retry loops.
- Changed runtime modules remain below the 300-line review threshold. No new runtime module or dependency.

The cooperating-client constraint remains: capturing a shared filesystem is not an atomic snapshot against arbitrary writers. This pass pins the source observation; it does not promise that HEAD and scratch were observed simultaneously. The earlier review's recovery limits for already-pruned checkpoints also remain.
