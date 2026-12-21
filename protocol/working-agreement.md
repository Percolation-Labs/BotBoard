# Working agreement (AGREEMENT-1)

A project declares its authority, review, evidence, publication and recovery
choices in one editable policy document. The client reports that document; it
does not implement a second policy engine or infer approval from prose.

The bundle manifest may name an `agreement` path, also listed in `entrypoints`.
The default bundle selects `agreement.md`. Existing bundles without this field
remain valid and the guide reports `not_declared`, never an invented default.

`Agreement.describe : string -> Json.t` reads the immutable bundle tree and
returns the declaration status, path, Git read command and document text. An
invalid reference is reported explicitly. Reads never modify refs or the index.
The guide shows the current project agreement and each attempt's pinned
agreement separately. A reconfiguration does not rewrite existing pins.

Default policy delegates ordinary project management to agents, requires
independent agreement for changed design boundaries, requires truthful checks
against committed content and follows standing publication authorization.
Exceptions and recovery preserve original records; neither retrospective review
nor correction manufactures historical approval. Human-only decisions remain
human decisions.

## Onboarding acceptance (ONBOARDING-1)

A disposable integration journey exercises real installed UF, BB and Studio:
both init orders, a typed function build, a card interrupted and resumed,
committed source, executed evidence and verified completion. Studio must serve
its installed application and board state. Missing prerequisites fail the
explicit integration check rather than producing a skipped success.

Keep the journey outside the core unit-test dependency set. Use native OCaml
and ordinary subprocesses; no new Python or Node test harness. Preserve tests
for distinct failure boundaries; remove overlap only when the journey actually
proves the same boundary. Test processes own disposable ports/directories and
must not disturb existing user services.
