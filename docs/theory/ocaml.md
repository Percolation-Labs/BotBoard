# Surface engineering theory: OCaml

OCaml surfaces inherit every [general principle](readme.md), SE-1 to SE-18,
and are measured by the same aging hypotheses. This page explains what OCaml
changes and which extra principles follow. The operational rules are in
[ocaml-policy.md](../../defaults/bundle/ocaml-policy.md). Theory IDs here are
`TML-n`, distinct from that policy's section IDs `ML-n`. BotBoard's own client
is written in OCaml under these principles.

## What OCaml changes

OCaml's compiler enforces several things the general theory otherwise leaves
to review. An `.mli` masks its implementation, and an omitted definition does
not compile when used from outside. An abstract type can only be built through
the module's own functions. Variants with exhaustive matching make every
consumer handle every declared case. Each top-level module compiles separately
against its compiled interface. Dune makes the library the unit of dependency.
So in OCaml, many SE principles can be enforced by the compiler, not by a
separate gauge.

## Principles

### TML-1 The .mli is the interface control document

Refines SE-1 and SE-2. Realised by ML-2.

The `.mli` states what crosses the boundary: types, operations, errors and
documented effects. Anything not in it is hidden by the compiler, which is
Parnas's information hiding with no reliance on convention. Agree and review
`.mli` files before parallel implementation. A consumer compiled against the
agreed `.mli` is evidence the consumer fits the contract, even before the
provider exists.

Signal: interface files change in few, explicit cards (H5).

### TML-2 Abstract types make invalid values unconstructible

Refines SE-13 and SE-16. Realised by ML-2.

Expose a type abstractly with a checked constructor and the invariant is
enforced once at the boundary. It is a poka-yoke: other modules cannot build
a value that breaks the invariant. Agents do not need to read or repeat the
validation.

Signal: invariant violations are caught at construction, not after finish (H7).

### TML-3 Variants make interface change visible to every consumer

Refines SE-10 and SE-12.

Model expected failures and states as variants and match them exhaustively.
Adding a case makes every consumer that has not handled it fail to compile,
so the impact set of that change (SE-4) is computed by the compiler. Keep
unexpected exceptions separate so they cannot pass as handled cases. Do not use
wildcard matches over a public variant. They hide future cases from this check.

Signal: consumer rework after an interface change is found at compile time,
not at integration (H5, H6).

### TML-4 The library is the unit of ownership and dependency

Refines SE-3, SE-5 and SE-7. Realised by ML-1 and ML-3.

A Dune library stanza lists its direct dependencies; that list is the declared
edge set. With `implicit_transitive_deps false`, an undeclared transitive use
fails to compile. `forbidden_libraries` keeps an executable from linking a
library even indirectly. `private_modules` and an explicit root `.mli` narrow
what a wrapped library exposes. Map each library's files to one module in the
project map, so a card's permitted surface and the compiler's boundary coincide.

Signal: declared `surfaces.json` uses match `dune describe` library edges (H8).

### TML-5 Effects are passed in, not reached for

Refines SE-5 and SE-17. Realised by ML-2.

Pass clocks, storage and Git operations as arguments, records of functions or
functor parameters. A pure decision module then has no effects to stub, and
its tests are deterministic evidence any agent can reproduce. BotBoard does this:
pure transitions in `lib/protocol` take observed time as an input.

Signal: core tests run without fixtures; change cost stays flat (H1).

### TML-6 Compile a consumer to check the real API

Refines SE-9 and SE-12. Realised by ML-4.

Hiding can leak. A `private_modules` entry alone can leave a submodule reachable
through the library. Each claimed guard therefore needs an observed negative case.
Build a legal caller, then change one thing to break it and confirm the
diagnostic. A well-typed wrong value still needs a behavioural test. The type
checker proves shape, not meaning.

Signal: every claimed compiler gate has a recorded failing fixture.

### TML-7 Pin the toolchain

Refines SE-11 and SE-15. Realised by ML-4.

Compiler, Dune and ocamlformat versions change warnings and formatting. Pin them,
use the same commands locally and in CI, and record versions with evidence.
Otherwise a formatter drift looks like a contract fault.

Signal: culture faults not caused by version drift (H7).

## Sources

Opened for this page, in addition to the [general sources](readme.md#sources):

- OCaml documentation, [Modules](https://ocaml.org/docs/modules).
- Dune references are linked from [ocaml-policy.md](../../defaults/bundle/ocaml-policy.md).
