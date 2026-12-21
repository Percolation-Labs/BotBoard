# V0 acceptance and planned V1 conformance

This directory holds the v0 acceptance suites and the planned v1 conformance cases. Start with the [finite v0 stabilization plan](stability-plan.md) and its explicit invariants, parameter partitions and stopping condition.

See the [complete V1 acceptance matrix](v1-acceptance.md) for requirement coverage and the installed-client journey.

## Stabilization suites

`stability_matrix.py`, `stability_batches.py` and `stability_faults.py` exercise those boundaries through the public executable. They share only a small real-Git fixture in `stability_support.py`.

## What `dune runtest` runs

`dune runtest` executes the CLI integration, setup, HTML, state-validation, adversarial-boundary and typed-client suites using disposable Git repositories. It covers the implemented [v0 contract](../protocol/v0.md).

| Suite | What it checks |
| --- | --- |
| Validation | Corrupts snapshots across 27 identity/reference/authority cases and checks that both reads and mutations fail closed; it also covers historical evidence and failed-push diagnostics/retry. |
| `review_boundaries.py` | Nested commands, whitespace roots, shallow history, exact checkpoint reachability after mutation and Git pruning, changed capture inputs, and interrupted restore preservation. |
| `review_protocol_edges.py` | Symbolic-ref isolation, source movement during capture, bundle file types and setup rejection before side effects. |
| `commit_guard.py` | The C2 commit-guard slice, including a real pre-commit hook under `core.hooksPath`. |
| `review_transport.py` | Unrelated tag preservation, failed authority selection and scaffold rejection for unsupported source paths. |
| `coordinator.py` | WAKE-1. Competing workers, listener delivery, custom handler isolation, coalescing and exit status. |
| `role.py` | ROLE-1 and SESSION-1. Real Git leases and deterministic provider programs cover session choice, introduction replay, stale replies, cross-checkout takeover and recovery. |
| Typed client | Drives real Git through `Client.execute` and checks compatibility replay through `Client.run`. |

Both adversarial suites also run against SHA-256 repositories locally.

Run the same suite against an installed binary:

```sh
python3 test/integration.py /path/to/bb
```

## Installed Studio lifecycle

`python3 test/studio_startup.py /path/to/installed/bb` checks custom-port reuse, conflicting port requests, duplicate-server rejection, restart token rotation and lock-file safety against the packaged server.

## Planned v1 cases

The table below is the broader v1 destination; do not add dummy green tests for its unimplemented promises.

| Concern | First observable case |
| --- | --- |
| Registration | Two clones race to select a bundle; one stale update is rejected and the exact accepted tree is retrievable. |
| Identity | Renaming preserves identity; a stale attempt cannot borrow a successor's claim. |
| Allocation | Competing claims converge to one accepted holder; expiry never implies the former process has stopped. |
| Surfaces | Separate-file work proceeds; out-of-scope and unauthorized interface publication are refused. |
| Transitions | A lost push response can be reconciled; identical operation retries do not duplicate effects. |
| Preparation | Default editing completes without try; interruption between filesystem effects and board recording is recoverable. |
| Recovery | A fresh clone resumes a handed-back draft and preserves newer shared work. |
| Communication | Reader restart preserves durable delivery semantics; dropping optional signals does not erase authority. |
| Policy changes | Existing attempts retain pinned rules; unsupported mandatory settings are rejected. |

How to test them:

- Exercise real Git repositories and two independent clones.
- Inject rejection, disconnection and interruption at defined boundaries.
- Tests must go red on the fault they claim to detect.
- Report implemented coverage separately from planned cases.

## Large offline boards

`large_board.py` verifies complete snapshot data, CSP escaping, immutable source/board refs and complete instruction export despite capped previews.

`large_board_fixture.py` builds a valid real-Git snapshot efficiently, without thousands of CLI setup mutations. The full browser fixture has:

- 5,000 primary cards
- 50,000 exact files
- 1,000 agents
- 10,000 checks/messages
- 10,500 receipts
- plus a second small project

`board_paging.cjs` checks all seven tabs, page boundaries/sizes, off-page search, project isolation, rapid tab changes, completed-work disclosure, receipt details, empty results, all 50,000 owned paths, Unicode previews, mobile overflow, print and script-disabled fallback.

Linux CI installs pinned Playwright for this development-only test; the product remains a standalone offline HTML file with no browser-library dependency.

### Run locally

Generate a fresh fixture, export `board.html` from that repo, then run the browser test:

```sh
python3 test/large_board_fixture.py /tmp/new-bb-scale /path/to/bb
# export board.html from /tmp/new-bb-scale
node test/board_paging.cjs /path/to/playwright /tmp/new-bb-scale/board.html /tmp/new-bb-scale
```

Set `BB_CHROME` only when using an existing Chrome executable instead of Playwright's managed Chromium.

### Surfaces

`surface_board.py` covers immutable surface declarations, editable language policy scaffolding, historical card checks and invalid dependency/ownership partitions.

`board_surface.cjs` is an additional browser journey for the retained team demo; the generic large-board browser acceptance covers bounded DAG selection in CI.

## Interface flow example

Run `dune build @test/examples` separately from the regression suite (TEST-9).
Live Claude Code and Codex smoke checks also stay outside the permanent suite.
Use a disposable board and synthetic, shareable context. Hand off an existing
session, ask for a previously agreed public card decision, then verify the
reply and release the lease. Never rely on identical wording across runs.

`examples/interface-flow/run.py` exercises three scripted actors with:

- concurrent request publication
- guarded conflict retry
- contested contract acquisition
- separate projection checkpointing
- pinned consumer adoption
- delegated fixture delivery with contested file and contract claims
- actual source publication and complete release

It does not substitute for language-specific provider/type tests.

## Acceptance records

Keep reusable scenarios and coverage limits here; put execution results, exact revisions and decisions in the source commit/PR and bb evidence. Do not maintain review-round reports.

### Scoped cap exceptions

Owned by the test surface: the ordered browser journey in board_paging.cjs and fixture assembly in large_board_fixture.py retain their sequential acceptance/setup structure.

- Their compensating checks are the end-to-end browser assertions and fixture validation.
- This is not a blanket exemption for tests. Production functions retain separate responsibilities.
- Pagination bounds mounted DOM, not snapshot size, export memory or search cost.
# Installed cross-project journey

`onboarding.exe BB UF STUDIO_HOME` exercises real UF, BB and Studio installations
in both init orders. See [the CI interface](../ci/README.md#installed-onboarding-journey).
It is an explicit integration executable, outside the core `runtest` alias.
Its broad success path complements the focused transport, ownership and recovery
failure tests; those tests retain distinct failure boundaries.

