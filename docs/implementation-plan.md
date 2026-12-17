# Implementation slices

Everything below is planned. The current executable is a shell.

1. **Protocol foundation and registration.** Settle versioned schemas and error types. Implement read-only board inspection, guarded initialization and immutable working-protocol registration. Demonstrate two-clone conflict rejection and exact bundle retrieval.
2. **Identity, cards and surfaces.** Register agents, create cards and validate project maps. Keep policy selection separate from protocol semantics.
3. **Claims and attempts.** Define clock assumptions, expiry, renewal and takeover. Demonstrate stale-attempt rejection; do not infer it from a local lock.
4. **Publication and evidence.** Add the shared-tree adapter selected by the example bundle. Model local effects and Git acceptance separately; test interruption recovery. No mandatory try step.
5. **Checkpoint handoff.** Capture coherent, reachable data, transfer responsibility and restore on a fresh clone.
6. **Read-side messaging.** Durable message consumption and cursors. Add replaceable signals only when useful and without giving them authority.

Measure local transition cost, remote round trips, bytes transferred, conflict/retry frequency and recovery time. Prefer batched Git access and current-state reads before adding caches or another service. No benchmark numbers are claimed by this scaffold.
