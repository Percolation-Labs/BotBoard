# V0 stabilization gate

The defined gate passes on the current local build. This pass replaces an open-ended bug hunt with a finite model of the implemented surface: explicit invariants, parameter partitions, boundary combinations, ordered sequences and publication failure stages. The [coverage plan](../test/stability-plan.md) defines both the argument and its limits.

## What the model predicts

Different classes of bugs need different combinations:

- State, authority and operation jointly determine legal transitions. Test their complete product.
- Policy and evidence jointly determine completion. Test their complete product separately, then test policy changes across attempts.
- Order matters for superseding evidence, resource release and stale attempts. Test sequences and permutations, not just isolated calls.
- Concurrent publication has winners, conflicts and unknown outcomes. Test competing requests, duplicate delivery and independent requests with explicit retries under both local and remote authority.
- Filesystem and transport failures occur at specific effect boundaries. Inject faults there and check accepted state and preserved work, instead of multiplying every fault across every command.

The oracles are observable: accepted board tips and parents, exact receipts, card/holder/resource consistency, preserved source HEAD and staged index bytes, worktree/scratch bytes, and eventual visibility of accepted independent operations. They do not import the production transition implementation.

## Completed coverage

| Gate | Executed coverage | Result |
| --- | --- | --- |
| Card transition matrix | 4 states × 3 authority cases × 7 operations = 84 cells | Pass |
| Completion matrix | 3 policies × 5 evidence classes = 15 cells | Pass |
| Input and read partitions | 8 identifier boundaries, 6 text classes, 4 scoped-read cases | Pass |
| Captured request identity | Hand-back, registration and configuration replay; changed captured inputs conflict | Pass |
| Contended batches | Eight callers for claims, independent messages, duplicate delivery and operation-ID collisions; two competing resource holders; local and remote authority | Pass |
| Ordered sequences | Capacity boundary, active map change refusal, pinned policy, exact-commit evidence, pass→fail→pass, waiting, resource release, hand-back and stale-attempt refusal | Pass |
| Independent order | All 6 permutations of three independent operations yield equivalent accepted records | Pass |
| Publication failures | 6 stages × 2 authority modes = 12 cells, including lost response and unreadable/malformed reconciliation | Pass |
| Connection changes | Default authority changes during capture; command continues on its selected connection | Pass |
| Remote topology | Different fetch/push repositories cannot produce false acceptance at the read authority; corrected configuration permits exact retry | Pass |

Successful mutations in the transition matrix are replayed with their original operation IDs and must not create another accepted commit. Rejected mutations preserve the board tip and source. Claim has no attempt parameter, so its stale-attempt column intentionally repeats an equivalent request; the cell count is coverage accounting, not a statistical confidence score.

Existing suites retain coverage for corrupted snapshots, path/cwd boundaries, shallow history, Git pruning, partial restore, symbolic refs, unsupported bundle entries, transport settings, HTML escaping, terminal output and typed-client calls.

## Defects closed at shared boundaries

1. Unknown message scope returned an empty successful result. It now rejects an unknown project consistently with other scoped reads.
2. Remote push success was treated as board acceptance even when Git's push URL addressed another repository. The Git adapter now distinguishes local acceptance from remote acknowledgement requiring verification. The client resolves the receipt at the read authority before reporting success.
3. Malformed reconciliation data after an accepted publication was reported as invalid input. It now reports an unknown outcome with the retry operation ID, preserving recovery semantics.
4. Preparation and publication could reconnect to different default authorities. The selected connection is passed explicitly through preparation and reused for publication and reconciliation.

These changes add no storage schema, production dependency, runtime module, coordinator, lock or automatic retry loop. Remote writes now incur a receipt read after a successful push. That is the cost of verifying acceptance at the authority the caller reads. A write already sent to a misconfigured push destination cannot be undone by this verification.

## Final execution evidence

- `dune runtest`: all 43 Python test methods plus the typed OCaml test passed. The matrix subcases and concurrent commands are included within those methods, not counted as extra methods.
- The final matrix, batch and fault suites also passed with SHA-256 repositories against a frozen copy of the same binary. They took approximately 42, 24 and 8 seconds respectively on this machine; these are run durations, not performance benchmarks.
- OCaml formatting and diff-whitespace checks passed.
- New test modules are 95–149 lines; their longest functions are 25–30 lines. The runtime remains within the repository's file-size limits.
- The gate is wired into Dune and installed-client CI, including SHA-256. Hosted CI has not been run or claimed as passing for these unpublished edits.

Tested binary SHA-256:

```
37a64a027152cdd5a3c6b39085e7a33869b72363348a079efb3fe33c454b9118
```

One exploratory SHA-256 run was invalidated when a concurrent rebuild briefly removed its executable. It is not counted as passing evidence. The final rerun used a frozen binary and matching hash. Its logs and JSON results are retained locally at:

```
/var/folders/63/556byrl54f3c5rw7tf3h8cnw0000gn/T/bb-stability-gate-aa6chrdo
```

## Stopping rule and remaining bounds

The gate is complete with zero unexplained invariant failures. Future protocol/effect changes must retain it, and new defects must name the violated invariant or missing parameter partition. This gives future review a concrete starting point and stopping rule.

This is bounded assurance for v0, not formal verification or proof over arbitrary-length traces and all thread schedules. Eight concurrent callers were exercised; no maximum supported load is inferred. Arbitrary raw-ref writers, hostile same-user filesystem changes, network timeout guarantees, unbounded snapshot growth, cross-platform filename normalization and long-running load tests remain outside this evidence. Git transport credentials/URLs are external configuration; the selected remote name and board ref are pinned, not every external Git setting.

No new browser, Homebrew or release-installation result is claimed in this pass. Existing recovery limitations for already-pruned checkpoints remain. All review and stabilization changes are local and unpublished.
