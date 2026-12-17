# 03 · Surface engineering

The full [surface-engineering classification](../examples/v0/bundle/surface-policy.md) is the preserved theory and working-policy reference: culture is project-wide and not drawn; topology includes modules, shared types/things and directed flows; private implementation stays internal. The following authority requirements are an orthogonal concern, not a replacement classification.

The project map defines modules, exact file ownership, interface boundaries, allowed dependencies and declared shared resources. A resource records its owner and allowed readers, writers or runners. A card names modules rather than inventing an unrelated file-pattern language.

Three sets MUST be distinguished:

| Set | Meaning |
| --- | --- |
| Permitted surface | Modules the card may change. |
| Held surface | Files and contracts its current attempt holds. |
| Impact surface | Dependencies and behaviors the proposed change may affect. |

Opening a file for coordinated editing requires it to be in scope and its claim to be available. An interface change requires contract authority. Two cards can hold different files within one module. An import dependency grants no write authority over the dependency.

The core represents surfaces and dependency relations. Language-specific analysis and evidence providers report what changed; the protocol records their identity and input version. The client MUST NOT present a heuristic impact estimate as complete proof of semantic independence.

The selected bundle defines check-selection policy. The shared-tree example recommends checking changed modules and known consumers of changed interfaces, with a central combined build as the final net.

Acceptance: allow separate-file concurrency; reject out-of-scope publication; require contract authority for a declared interface change; show that affected modules can exceed the edited modules.

Every tracked source file has exactly one declared module owner. New files need an explicit map update; deletion does not erase the historical ownership of evidence. Shared refs, settings, environment inputs, external commands and shared types are also boundary resources with declared readers/writers/runners. Import analysis alone cannot establish a complete impact surface. Exact representation and active-claim compatibility are closure item C2.

Scope extension changes permitted modules through an accepted transition with a reason; it does not steal occupied resources. File and contract acquisition/release are explicit operations. See the [lifecycle catalog](operation-catalog.md).

## Working pattern available over v0

[Interface negotiation](../examples/interface-flow/protocol.md) maps consumer requests, holder review and projected contracts onto existing cards, messages and checkpoints. This is a shipped working-protocol convention, not implementation of typed request queues or automatic projection authority in the v0 core. Provider authority stays on its work card; separate projection cards carry portable candidate bytes. Only actual source publication and real-provider evidence can establish delivered compatibility.
