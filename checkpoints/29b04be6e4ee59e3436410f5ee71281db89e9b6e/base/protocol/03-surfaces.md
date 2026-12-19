# 03 · Surface engineering

The project map declares modules, file ownership and shared resources. A card's permitted, held and impact surfaces are distinct, and editing a file or interface needs the matching claim or contract authority.

## Relation to the surface-engineering classification

The full [surface-engineering classification](../defaults/bundle/surface-policy.md) is the preserved theory and working-policy reference:

- culture is project-wide and not drawn;
- topology includes modules, shared types/things and directed flows;
- private implementation stays internal.

The following authority requirements are an orthogonal concern, not a replacement classification.

## Project map

The project map defines:

- modules;
- exact file ownership;
- interface boundaries;
- allowed dependencies;
- declared shared resources.

A resource records its owner and allowed readers, writers or runners. A card names modules rather than inventing an unrelated file-pattern language.

### Ownership and boundary resources

Every tracked source file has exactly one declared module owner. New files need an explicit map update; deletion does not erase the historical ownership of evidence.

Shared refs, settings, environment inputs, external commands and shared types are also boundary resources with declared readers/writers/runners.

Exact representation and active-claim compatibility are closure item C2.

## Three surfaces

Three sets MUST be distinguished:

| Set | Meaning |
| --- | --- |
| Permitted surface | Modules the card may change. |
| Held surface | Files and contracts its current attempt holds. |
| Impact surface | Dependencies and behaviors the proposed change may affect. |

## Editing authority

- Opening a file for coordinated editing requires it to be in scope and its claim to be available.
- An interface change requires contract authority.
- Two cards can hold different files within one module.
- An import dependency grants no write authority over the dependency.

Scope extension changes permitted modules through an accepted transition with a reason; it does not steal occupied resources. File and contract acquisition/release are explicit operations. See the [lifecycle catalog](operation-catalog.md).

## Impact analysis and checks

The core represents surfaces and dependency relations. Language-specific analysis and evidence providers report what changed; the protocol records their identity and input version.

The client MUST NOT present a heuristic impact estimate as complete proof of semantic independence. Import analysis alone cannot establish a complete impact surface.

The selected bundle defines check-selection policy. The shared-tree example recommends checking changed modules and known consumers of changed interfaces, with a central combined build as the final net.

## Acceptance

- Allow separate-file concurrency.
- Reject out-of-scope publication.
- Require contract authority for a declared interface change.
- Show that affected modules can exceed the edited modules.

## Working pattern available over v0

[Interface negotiation](../examples/interface-flow/protocol.md) maps consumer requests, holder review and projected contracts onto existing cards, messages and checkpoints.

This is a shipped working-protocol convention, not implementation of typed request queues or automatic projection authority in the v0 core.

- Provider authority stays on its work card.
- Separate projection cards carry portable candidate bytes.
- Only actual source publication and real-provider evidence can establish delivered compatibility.
