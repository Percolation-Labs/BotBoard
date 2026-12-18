# Surface engineering theory: TypeScript

TypeScript surfaces inherit every [general principle](readme.md), SE-1 to SE-18,
and are measured by the same aging hypotheses. This page explains what
TypeScript changes and which extra principles follow.

- **Operational rules:** [typescript-policy.md](../../defaults/bundle/typescript-policy.md).
- **IDs:** Theory IDs here are `TTS-n`.

## What TypeScript changes

- TypeScript's type compatibility "is based on structural subtyping".
- The handbook states that its type system is deliberately not sound. Parameter bivariance and optional-parameter rules are examples.
- Types are erased at run time.
- Packages can declare their public entry points with the `exports` field.
- Project references split a program into separately built projects that consume each other's declaration output.

The type checker gives strong local feedback. Boundaries depend on
configuration and runtime validation.

## Principles

### TTS-1 Structural typing needs explicit identity where meaning differs

> Use branded or nominal patterns for identities and units that must not mix. Check substitutability of fakes and providers with behaviour tests, not only by type compatibility.

**Refines** SE-2 and SE-9.

Two types with the same members are interchangeable to the checker even if
they mean different things, such as a user ID and an order ID, or meters and
seconds. Agents will pass whichever value fits.

- **Signal:** defects from mixed-up identifiers (H7).

### TTS-2 Validate at entry because types are erased

> Validate external data once with a schema at the boundary, derive the static type from that schema, and forbid `any` and unchecked assertions in public interfaces.

**Refines** SE-2, SE-13 and SE-16.

A type assertion on parsed JSON promises nothing. This is the same poka-yoke
as TPY-2.

- **Signal:** rejected-input tests exist for every public boundary.

### TTS-3 The package exports field is the published interface

> Adding or narrowing `exports` is a breaking change and goes through the interface workflow.

**Refines** SE-1, SE-3 and SE-10.

When `exports` is defined, "all subpaths of the package are encapsulated", and
importing anything else fails with `ERR_PACKAGE_PATH_NOT_EXPORTED`.

This is not strong encapsulation, since an absolute path still loads. It does
make the public surface explicit and reviewable.

- **Signal:** consumer rework per interface change (H5).

### TTS-4 Project references are compile boundaries

> Align project references with modules in the project map.

**Refines** SE-5, SE-7 and SE-14.

- A referenced project must be `composite`. It emits declarations, and its consumers type-check against those declarations instead of its source.
- Splitting `src` from `test` this way stops implementation code importing tests.
- `tsc -b` builds in dependency order and skips up-to-date projects, which supports fast push checks on affected surfaces.

- **Signal:** push-check latency stays within budget as the codebase grows (H1).

### TTS-5 Declaration output is the reviewable contract

> Review changes to declaration output as interface changes. Prefer explicit types on exported functions so the declared contract does not shift with the implementation.

**Refines** SE-10 and SE-18.

The emitted `.d.ts` for a module is its public surface as consumers see it. A
build can succeed while silently widening that surface, for example through an
inferred return type.

- **Signal:** interface churn concentrated in explicit interface cards (H5).

### TTS-6 Strictness is a tolerance

> Enable `strict` and treat each relaxation as a scoped exception with owner and reason.

**Refines** SE-15 and SE-16.

- Use the project's dependency checker for import boundaries and the linter's complexity rule for the shared caps.
- A bundler that builds is not a type check.
- Prove rejection of an incompatible type and a forbidden import before claiming either gate.

- **Signal:** share of code within caps and strict settings stays flat (H8).

## Sources

Opened for this page, in addition to the [general sources](readme.md#sources):

- TypeScript handbook, [Type Compatibility](https://www.typescriptlang.org/docs/handbook/type-compatibility.html) and [Project References](https://www.typescriptlang.org/docs/handbook/project-references.html).
- Node.js documentation, [Packages: exports](https://nodejs.org/api/packages.html).
