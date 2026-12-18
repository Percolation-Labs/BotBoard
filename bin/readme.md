# Inspect the system, not just the queue

The Surfaces tab connects a declared module DAG with ownership and card scope. Work cards show the same structure from the card's side.

## The Surfaces tab

Select a node to inspect its responsibility, public interface files, providers, consumers, contract clauses and check obligations. Arrows run from consumer to provider.

| View | Limit |
| --- | --- |
| Overview | At most 40 nodes. |
| Focus on any registered module | Its immediate neighborhood, with the same explicit limit. |

All modules remain selectable and all owned files remain searchable below the graph.

## Work cards

Work cards show permitted modules, uses and used-by relationships. Expand the interface contract or work details to inspect clauses, held resources, pinned instructions and policy, recovery context and recorded checks against exact commits.

Completed cards retain these details and their historical evidence.

### Historical details

- Original actors, attempt IDs, pinned bundles and policies are recovered from accepted receipt snapshots where available; an absent history is not invented.
- The current project declaration is shown; it is not retroactively substituted for an old attempt's pinned bundle.
- The board has no trustworthy completion timestamp or elapsed-time field, so it does not fabricate these P8-era details.

## Declare the map in the selected bundle

Add `surfaces.json` beside your bundle's `manifest.json`, then run `bb project configure`.

The viewer reads it from the immutable bundle selected in the board snapshot, never from unregistered local edits. This is optional presentation metadata in an ordinary bundle file; it adds no fields to the v0 board wire format and grants no authority.

```json
{
  "format": 1,
  "modules": {
    "api": {
      "summary": "Translate requests into domain operations.",
      "interfaces": ["src/api/interface"],
      "uses": ["store"],
      "checks": ["api-contracts", "consumer-compatibility"],
      "clauses": ["A rejected request leaves stored values unchanged."]
    },
    "store": {
      "summary": "Own durable values behind a small storage boundary.",
      "interfaces": ["src/store/interface"],
      "uses": [],
      "checks": ["store-contracts"]
    }
  }
}
```

### Field rules

- Module IDs must already exist in the registered project map.
- Interface paths must be exact files owned by that module.
- `uses` names registered modules.
- `summary` is text; `interfaces`, `uses`, `checks` and `clauses` are optional string lists.

### What the graph does not tell you

Undeclared modules remain visible and are labelled undeclared. Missing declarations do not mean independence. The graph does not discover imports or prove semantic impact completeness.

### Validation

Format 1 requires an acyclic dependency graph. Invalid JSON, unknown fields or modules, foreign interface files and cycles produce a visible diagnostic and no DAG. The underlying board and ownership explorer remain available.

The display parser limits a declaration to 1 MiB; Git reading still loads full bundle blobs.

Check names are obligations for agents and CI, not executable commands interpreted by the viewer.

## Editable language policy

New scaffolds include `.botboard/bundle/language-policy.md` as a selector and separate `python-policy.md`, `ocaml-policy.md` and `typescript-policy.md` files. These files are embedded in the executable and shipped in the example bundle.

Edit the relevant language file for interface conventions, checker selection, strictness and exceptions, then run `bb project configure`.

Existing projects can copy the selected policies into their bundle, link them from the selector and register their entrypoints before configuring.

### Where each detail belongs

The client contains no language-specific policy engine. Keep these details in the policy file.

| Detail | Where it belongs |
| --- | --- |
| Dependencies and interface clauses | `surfaces.json` |
| Acceptance | The card |
| Observed checks | Evidence |

### Three mechanisms

The Working protocol tab distinguishes three mechanisms:

- Client-enforced: registered scope, cooperative resource claims and the selected completion policy.
- Project-instructed: interface discipline and the editable language policy.
- Externally checked: static typing, import boundaries and behavior tests run by the project's existing tools and CI.

### What a green card proves

V0 `verified` completion requires its existing exact-commit evidence condition. It does not require every name in `surfaces.json`, execute a checker, inspect edits or attest a reported result.

A stricter mandatory check-set gate is not silently implemented by this viewer change. A green card is therefore not proof that every declared policy has been enforced.
