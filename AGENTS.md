# Working in BotBoard

This is currently a scaffold. Do not infer permission to implement the protocol from placeholders, examples or TODOs. The user requested shell structure only.

Read `protocol/README.md` before changing protocol definitions. Keep current behavior and intended behavior distinct. Only `--help` and `--version` are implemented.

Keep the board protocol independent of example workflow preferences. Shared-tree editing and its prompts live in `examples/bundles/shared-tree`; protocol invariants live in `protocol/`.

Use Git's existing machinery. Do not implement Git object formats, hashing, packing, refs, merge or transport. Do not introduce a coordinator server, mandatory worktrees or a message broker.

Keep pure transition decisions separate from Git and filesystem effects. Define the observable failure and recovery contract before implementing a transition. Every new implemented guarantee needs a meaningful conformance case; do not make placeholder tests pass for unimplemented behavior.

Build with `dune build`. No protocol test suite exists yet. Do not describe `dune runtest` as protocol validation until real tests are present.
