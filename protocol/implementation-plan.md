# Implementation slices

This is the remaining v1 destination. [V0](v0.md) implements a narrower critical path with its own closed contracts and executable acceptance.

Each slice must name its [V1 requirements](v1-destination.md) and close its [contract blockers](contract-closure.md) before dependent runtime work.

## Slices

0. **Contract closure.** Resolve C1/C2 for foundation, C3 for claims, C4/C5 for workspace/evidence, C6 for messaging and C7 for packaging.
   - These are bounded specification tasks, not new subsystems.
   - Record typed contracts, examples and negative cases in the relevant concern.
   - Do not implement guessed wire formats or silently substitute timestamp assumptions.

1. **Protocol foundation and registration.** Settle versioned schemas and error types. Implement read-only board inspection, guarded initialization and immutable working-protocol registration. Demonstrate two-clone conflict rejection and exact bundle retrieval.
2. **Identity, cards and surfaces.** Register agents, create cards and validate project maps. Keep policy selection separate from protocol semantics.
3. **Claims and attempts.** Define clock assumptions, expiry, renewal and takeover. Demonstrate stale-attempt rejection; do not infer it from a local lock.
4. **Publication and evidence.** Add the shared-tree adapter selected by the example bundle. Model local effects and Git acceptance separately; test interruption recovery. No mandatory try step.
5. **Checkpoint handoff.** Capture coherent, reachable data, transfer responsibility and restore on a fresh clone.
6. **Read-side messaging.** Durable message consumption and cursors. Replaceable signals are outside v1 and never confer authority.

## Measurement

Measure:

- local transition cost;
- remote round trips;
- bytes transferred;
- conflict/retry frequency;
- recovery time.

Prefer batched Git access and current-state reads before adding caches or another service. No benchmark numbers are claimed by this scaffold.

## Packaging

Packaging has a separate [ordered release plan](../ci/release-contract.md).

- Build local package/install evidence before hosted publication and promotion.
- Do not add a worktree manager or P8 runtime dependencies to deliver it.

Read [the agent guide](../lib/readme.md) before dividing any slice across module interfaces.
