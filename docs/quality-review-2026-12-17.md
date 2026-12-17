# Second adversarial review

Reviewed installed 0.0.10 against real disposable repositories, then fixed the reproduced defects in the working tree. The fixes are not yet released. No development worktrees were created. Source edits and original scratch files were preserved.

## Findings and fixes

| Severity | Reproduction and consequence | Fix |
| --- | --- | --- |
| High | Capture a draft containing empty directories. The recorded checkpoint ID differs from the tree actually attached to the board. Expire reflogs and prune objects in the disposable fixture: the recorded object disappears and restore fails. | Compose board trees directly with standard Git `ls-tree`, `mktree` and `commit-tree`. This preserves exact attachment IDs across subsequent mutations without using an index. Recapture compares the actual attached ID, not merely path existence. |
| High | Run init from a source subdirectory. Root files disappear from the ownership map and nested files lose their prefix. The same cwd-sensitive tree listing affects registration validation, restore and displayed instructions. | Use full-root Git listings for each affected operation. |
| High | Initialize a repository whose name ends in a space, with an existing sibling matching its trimmed name. Scaffold files are written into the sibling. | Remove only Git's terminating newline from the repository path; preserve filename whitespace. |
| Medium | Register from a shallow clone, then fetch full history. Project configuration fails because the apparent source root changes. | Require complete history and one root for source binding. Reject shallow setup before scaffold creation, with an unshallow instruction. Board-only initialization still works. |
| Medium | Restore a draft with empty directories. Restore succeeds but omits those directories. A dangling symlink destination is reported as an IO error rather than an existing-destination conflict. | Restore tree entries as well as blobs; preserve executable modes. Check destinations with lstat and create files exclusively. |
| Low | Inject a Git read failure after the first restored file. Partial output is retained, but the error does not explain it. | Report that the incomplete destination was retained. Retrying into it remains a conflict, preserving the recovered files. |

## Verification

- Build and OCaml formatting checks passed; no whitespace errors in the diff.
- `dune runtest` passed: 23 Python test methods across integration, setup, HTML, snapshot validation and the new adversarial suite, plus the typed OCaml client test. Snapshot validation includes 27 corruption subcases.
- All five new adversarial test methods fail against installed 0.0.10 and pass against the working-tree binary. They are wired into Dune and installed-client CI.
- Checkpoint regression verifies exact attachment identity, another board mutation, reflog expiration and garbage collection, then restoration from a subdirectory with empty directories and executable bytes intact.
- Fault injection changes a file during capture: publication is rejected, board state is unchanged and the changed draft remains. A separate injected blob-read failure retains the first restored file and leaves board state unchanged.
- Existing integration checks cover competing remote claims, lost push responses, retries, stale attempts, policy pinning and source/index preservation.
- Chrome checks passed for project isolation, same-tab project switching, reload/deep links, keyboard tabs, receipt expansion, 390px viewport overflow and all-project printing. Desktop and mobile screenshots were inspected. Script-like message text remained inert.

## Recovery limits

This fixes future attachment writes; it does not reconstruct old objects already pruned by Git. An affected older checkpoint may still be recoverable from its original scratch directory or another copy. Preserve those sources. A fresh hand-back with the corrected client reattaches the exact capture; replaying an already accepted operation only returns its existing receipt.

Old shallow registrations and incorrectly generated ownership maps are not automatically migrated. Inspect and repair their configuration explicitly. Reinitialization deliberately preserves existing project settings.

Restore is not atomic: interruption can leave a partial destination. Inspect it and retry into a fresh directory. Filesystem access assumes cooperating processes; this is not an isolation boundary against a hostile process running as the same user. The board remains a read-only HTML snapshot, not a realtime service.

## Retained local evidence

Fixtures, original scratch, reproduction JSON, generated HTML and screenshots are under:

```
/Users/sirsh/code/bb-review2-ttp_2j24
```

The intentionally pruned repository is `draft/` inside that fixture only. Its original `scratch/` remains available. Browser evidence is `review-board.html`, `review-desktop.png` and `review-mobile.png`.
