# Language and interface policy

This is the shipped default, selected and editable by the project. Adapt paths, checker choices and strictness here. Keep language-specific rules in this file; the BotBoard client does not contain a Python, OCaml or TypeScript policy engine. A changed registered bundle applies to future attempts; active attempts keep their pinned revision.

## Shared requirements

Define the public boundary before dividing provider and consumer work: inputs, outputs, error cases, invariants and effects. Consumers depend on this boundary, not private implementation files. Name public interface files, dependencies and check obligations in `surfaces.json`. Describe acceptance on the card and acquire both file and contract claims for interface changes.

Use the project's existing toolchain. Check the changed module and consumers of changed interfaces. Record the actual command, result and exact committed revision with `bb check record`; a declared command or unrun check is not evidence. An agent must not report success until it has observed the result. CI should run the same checks on delivered contents. BotBoard records reported evidence; it does not execute these commands or authenticate their results.

## Python defaults

- Put public protocols and data types in a small `interface.py` (or the project's documented equivalent). Use `typing.Protocol` for interchangeable providers, typed dataclasses for records and explicit typed errors. Import public interfaces across module boundaries; inject providers instead of importing their private implementation.
- Annotate all public parameters and returns, including test fakes at boundaries. Avoid `Any`, untyped dictionaries and unchecked casts crossing an interface. Validate untrusted input before constructing domain types. Document and isolate any necessary type suppression.
- Use the project's existing checker in strict mode: for example `mypy --strict src tests` or a project-local Pyright configuration with `typeCheckingMode: strict`. Choose one; do not add two checkers by default. Adapt paths to the repository and pin the tool in its normal development dependencies.
- Include a typed composition site that assigns the concrete provider to its `Protocol`; otherwise an unused protocol does not establish conformance. Check consumers and contract-compatible fakes as well as providers.
- Run behavioral contract tests for invariants, effects and failure cases. Static typing alone cannot prove them. Use the project's lint/import-boundary check where available; a directory named `_impl` is a convention, not access control.

## OCaml defaults

Publish narrow `.mli` contracts with typed inputs, outputs and failures. Keep representation private and pure decisions separate from effects. Build consumers with the provider and run behavioral contract tests. Compilation verifies type compatibility, not all documented semantics.

## TypeScript defaults

Enable strict checking in the project's `tsconfig`. Publish small interfaces/types at module boundaries; validate external data at entry points. Avoid `any` and unchecked assertions at public boundaries. Run the existing type checker and behavior tests; a passing bundle/build step is not automatically a type check.

## Other languages and exceptions

Use the language's existing interface and checking tools. Add its rules here rather than adding language branches to the client. Record an exception's scope, reason and compensating check on the card or in the contract. Do not weaken global checking to complete one card.

## Standard tooling supports surface engineering

Use the project's established ecosystem tools before adding custom analysis. Select formatter, lint, static typing, complexity, import/dependency and behavioral checks in normal configuration files. Pin tool versions in the project's lockfile or development dependencies. CI and agents run the same gates. A configured check, a locally observed pass and remotely observed CI acceptance are distinct facts.

For Python, prefer Ruff for formatting/lint and its C901 McCabe check, a strict existing type checker, and Import Linter for declared dependency/layer and private-provider constraints. An example starting complexity limit is 10; select and change it in project configuration. Keep narrow, explained exceptions rather than blanket ignores. This replaces custom AST/import checkers where standard contracts cover the requirement. Static import tooling does not prove every runtime/ref/file/env crossing.

For OCaml, use the project-pinned ocamlformat, compiler/interface checks and Dune tests. Keep size/complexity review explicit when there is no selected automated checker; do not label a build or formatter as a complexity gate. For TypeScript, use the existing formatter, ESLint rules (including project-selected complexity), tsc strict checking and the established dependency checker where needed. These are language policy choices, not branches in the bb client.

Required checks must have useful observed failure cases: formatting drift, a lint violation, complexity above the selected threshold, incompatible provider/consumer types, and a forbidden dependency. A numeric complexity score supplements boundary review; it cannot establish semantic independence. Record the exact command, config revision, source revision and observed outcome.
