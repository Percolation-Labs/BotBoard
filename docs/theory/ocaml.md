# Surface engineering theory: OCaml

OCaml surfaces inherit every [general principle](readme.md), SE-1 to SE-18,
and are measured by the same aging hypotheses. This page explains what OCaml
changes and which extra principles follow.

- **Operational rules:** [ocaml-policy.md](../../defaults/bundle/ocaml-policy.md).
- **IDs:** Theory IDs here are `TML-n`, distinct from that policy's section IDs `ML-n`.
- BotBoard's own client is written in OCaml under these principles.

## What OCaml changes

OCaml's compiler enforces several things the general theory otherwise leaves
to review:

| Language feature | What the compiler enforces |
| --- | --- |
| `.mli` | It masks its implementation, and an omitted definition does not compile when used from outside. |
| Abstract type | It can only be built through the module's own functions. |
| Variants with exhaustive matching | Every consumer handles every declared case. |
| Top-level module | Each compiles separately against its compiled interface. |
| Dune | It makes the library the unit of dependency. |

So in OCaml, many SE principles can be enforced by the compiler, not by a
separate gauge.

## Principles

### TML-1 The .mli is the interface control document

> The `.mli` states what crosses the boundary: types, operations, errors and documented effects. Agree and review `.mli` files before parallel implementation.

**Refines** SE-1 and SE-2. **Realised by** ML-2.

Anything not in it is hidden by the compiler, which is Parnas's information
hiding with no reliance on convention. A consumer compiled against the agreed
`.mli` is evidence the consumer fits the contract, even before the provider
exists.

- **Signal:** interface files change in few, explicit cards (H5).

### TML-2 Abstract types make invalid values unconstructible

> Expose a type abstractly with a checked constructor and the invariant is enforced once at the boundary.

**Refines** SE-13 and SE-16. **Realised by** ML-2.

It is a poka-yoke: other modules cannot build a value that breaks the
invariant. Agents do not need to read or repeat the validation.

- **Signal:** invariant violations are caught at construction, not after finish (H7).

### TML-3 Variants make interface change visible to every consumer

> Model expected failures and states as variants and match them exhaustively. Do not use wildcard matches over a public variant.

**Refines** SE-10 and SE-12.

Adding a case makes every consumer that has not handled it fail to compile,
so the impact set of that change (SE-4) is computed by the compiler.

Keep unexpected exceptions separate so they cannot pass as handled cases.
Wildcard matches hide future cases from this check.

- **Signal:** consumer rework after an interface change is found at compile time, not at integration (H5, H6).

### TML-4 The library is the unit of ownership and dependency

> A Dune library stanza lists its direct dependencies; that list is the declared edge set. Map each library's files to one module in the project map, so a card's permitted surface and the compiler's boundary coincide.

**Refines** SE-3, SE-5 and SE-7. **Realised by** ML-1 and ML-3.

| Dune setting | Effect |
| --- | --- |
| `implicit_transitive_deps false` | An undeclared transitive use fails to compile. |
| `forbidden_libraries` | Keeps an executable from linking a library even indirectly. |
| `private_modules` and an explicit root `.mli` | Narrow what a wrapped library exposes. |

- **Signal:** declared `surfaces.json` uses match `dune describe` library edges (H8).

### TML-5 Effects are passed in, not reached for

> Pass clocks, storage and Git operations as arguments, records of functions or functor parameters.

**Refines** SE-5 and SE-17. **Realised by** ML-2.

A pure decision module then has no effects to stub, and its tests are
deterministic evidence any agent can reproduce.

BotBoard does this: pure transitions in `lib/protocol` take observed time as
an input.

- **Signal:** core tests run without fixtures; change cost stays flat (H1).

### TML-6 Compile a consumer to check the real API

> Each claimed guard needs an observed negative case. The type checker proves shape, not meaning.

**Refines** SE-9 and SE-12. **Realised by** ML-4.

Hiding can leak. A `private_modules` entry alone can leave a submodule
reachable through the library. Therefore:

1. Build a legal caller.
2. Change one thing to break it and confirm the diagnostic.

A well-typed wrong value still needs a behavioural test.

- **Signal:** every claimed compiler gate has a recorded failing fixture.

### TML-7 Pin the toolchain

> Pin compiler, Dune and ocamlformat versions, use the same commands locally and in CI, and record versions with evidence.

**Refines** SE-11 and SE-15. **Realised by** ML-4.

These versions change warnings and formatting. Otherwise a formatter drift
looks like a contract fault.

- **Signal:** culture faults not caused by version drift (H7).

## Sources

Opened for this page, in addition to the [general sources](readme.md#sources):

- OCaml documentation, [Modules](https://ocaml.org/docs/modules).
- Dune references are linked from [ocaml-policy.md](../../defaults/bundle/ocaml-policy.md).
