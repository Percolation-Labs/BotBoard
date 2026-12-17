---
name: surface-engineering
description: Define small outcomes and module boundaries so agents can coordinate authority and affected behavior.
---

# Shape the work before distributing it

For each card, state the outcome and observable acceptance. Name the modules it may change. Use the project map to resolve files, interfaces, dependencies and shared resources.

Distinguish permitted scope, currently held files/contracts and potentially affected modules. Different files in one module may be worked on concurrently. A caller dependency is not permission to edit that caller.

Always program against declared interfaces and divide responsibility through them. Agree inputs, outputs, errors, invariants and effects so providers and consumers can work independently. Do not depend on private representations or reach around a boundary. Use a small contract-compatible fake only when it enables independent progress.

Keep interfaces narrow and explicit. An interface change needs contract authority and a decision about affected consumers. Split cards when they combine unrelated outcomes; do not pretend a semantic dependency disappears because Git can merge the files.

Prefer extending an existing interface compatibly. If scope must change, record the extension before publishing outside the original surface. Keep the reason visible so the map can improve.
