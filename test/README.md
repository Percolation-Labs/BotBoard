# V0 acceptance and planned V1 conformance

Start with the [finite v0 stabilization plan](stability-plan.md) and its explicit invariants, parameter partitions and stopping condition. `stability_matrix.py`, `stability_batches.py` and `stability_faults.py` exercise those boundaries through the public executable; they share only a small real-Git fixture in `stability_support.py`.

See the [complete V1 acceptance matrix](v1-acceptance.md) for requirement coverage and the installed-client journey.

`dune runtest` executes the CLI integration, setup, HTML, state-validation, adversarial-boundary and typed-client suites using disposable Git repositories. The validation suite corrupts snapshots across 27 identity/reference/authority cases and checks that both reads and mutations fail closed; it also covers historical evidence and failed-push diagnostics/retry. `review_boundaries.py` exercises nested commands, whitespace roots, shallow history, exact checkpoint reachability after mutation and Git pruning, changed capture inputs, and interrupted restore preservation. `review_protocol_edges.py` checks symbolic-ref isolation, source movement during capture, bundle file types and setup rejection before side effects. Both adversarial suites also run against SHA-256 repositories locally. `review_transport.py` checks unrelated tag preservation, failed authority selection and scaffold rejection for unsupported source paths. The typed-client test drives real Git through `Client.execute` and checks compatibility replay through `Client.run`. It covers the implemented [v0 contract](../protocol/v0.md). Run the same suite against an installed binary with `python3 test/integration.py /path/to/bb`. The table below is the broader v1 destination; do not add dummy green tests for its unimplemented promises.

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

Exercise real Git repositories and two independent clones. Inject rejection, disconnection and interruption at defined boundaries. Tests must go red on the fault they claim to detect. Report implemented coverage separately from planned cases.
