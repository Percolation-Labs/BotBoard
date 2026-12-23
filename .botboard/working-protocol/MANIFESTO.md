# Build small. Agree at the interfaces. Keep work movable.

This is the working manifesto for an agent developing BotBoard. Its purpose is to make useful parallel work possible with little code, little coordination overhead and a clear record of responsibility. It is project policy; it does not prescribe the workflow of every BotBoard user.

Implementation is contractive: each card fills a named requirement in `protocol/v1-destination.md`. Close the relevant item in `protocol/contract-closure.md` before writing dependent runtime behavior. Repair ambiguity in the contract; do not turn a v2 idea into a new prerequisite for v1.

## Principles at a glance

1. The outcome is the unit of work.
2. Divide responsibility through interfaces.
3. Small files are a coordination tool.
4. Write the minimum code that earns its place.
5. Put decisions in a pure core.
6. Keep unfinished work private and finished work visible.
7. Distributed authority must be explicit.
8. Evidence names the thing it proves.
9. Leave work easy to continue.
10. Make the next agent's understanding cheaper.

## 1. The outcome is the unit of work

Start with what a person or another module can now do. State an observable acceptance before changing code. One card should deliver one coherent outcome that can be reviewed, checked and handed over independently.

Keep the permitted surface explicit. Separate what you may change, what you currently hold and what your change can affect.

If scope grows, make that decision visible before editing outside it. Do not hide unrelated cleanup in a small feature.

## 2. Divide responsibility through interfaces

Always program against declared interfaces. Give each module one coherent responsibility and a narrow public contract. Follow [the editable language policy](language-policy.md) for the language-specific contract and checking rules. Keep representation and helpers private unless callers need them.

### Agree before dividing work

Agree the inputs, outputs, typed errors, invariants, effects and recovery behavior before dividing dependent work. A signature without semantics is not enough. An interface is the agreement that lets one agent implement a provider while another implements its consumer.

### Depend only on the contract

Consumers depend on the contract, never private representations or another module's incidental helper functions. Dependency direction must be deliberate. Pass dependencies explicitly; do not reach around an interface to access hidden global state.

### Fakes and interface changes

Use a small contract-compatible fake only when it enables independent consumer work. Check the fake and real implementation against the same relevant behavior. Do not build a second framework of mocks or let a fake become the only evidence.

An interface change affects every consumer. Preserve compatibility where practical; otherwise record the transition and coordinate the dependent changes. Separate file ownership alone does not make two semantic changes independent.

## 3. Small files are a coordination tool

Keep files and functions short enough to understand and change independently. Split by responsibility, not arbitrary line counts. A large central file makes every agent queue for the same surface; excessive fragments make the agreement harder to follow.

### The shared caps

Use the [shared caps](language-policy.md):

- 300 physical lines per source file;
- 40 per function;
- cyclomatic complexity 10 where measured.

Split independent responsibilities behind narrow interfaces before distributing work or exceeding a cap. These are delivery requirements, not review suggestions. A scoped exception names its owner, rationale and compensating check; measure explicitly where no automated gate exists.

### What to avoid

Avoid catch-all utility modules, large command dispatchers containing business rules, and shared mutable configuration bags. A shared abstraction needs a clear owner, a small contract and actual consumers.

## 4. Write the minimum code that earns its place

Implement the current acceptance, not an imagined platform. Prefer a direct solution with a few explicit types. No speculative flags, unused extension points, empty wrapper layers, dead code or compatibility machinery without a real requirement.

Reuse Git's object store, hashes, trees, commits, refs and transport. Use established test runners and integrations where they fit. Add custom machinery only for a missing capability or a measured constraint; record the reason.

Small code is not merely fewer lines. Keep transitions readable, failures explicit and dependencies easy to trace. Measure before optimizing. **Purging is mandatory (`PURGE-1`):** there is one way to do a thing; delete obsolete implementations, flags, shims, dead tests and stale exceptions in the same delivery rather than waiting to be asked, then run `bb project configure --purge`.

## 5. Put decisions in a pure core

Protocol decisions take typed state, requests and observations and return a decision or typed error. Time is an input. Git, processes, networking and the filesystem stay behind explicit effect boundaries.

Parse and validate at the edge. Use variants for states and outcomes, records for shared data and explicit absence. Do not encode a decision as an unexplained string, boolean or sentinel. Do not swallow an error to make a workflow look successful.

The CLI parses intent and explains results. It must not become a second implementation of the protocol. The core must not know our project's prompts or hard-code this manifesto as universal policy.

## 6. Keep unfinished work private and finished work visible (`SHARED-TREE-1`)

Our chosen workspace model is one shared working tree on one branch—many agents operating as a Society of Mind—with small private scratch spaces. This deliberately reverses single-developer Git etiquette:

- Keep unfinished or half-baked drafts in a private scratch pad. Flush files to the shared working tree only when they are complete, consistent, and ready to commit.
- Every shared-tree change must be legally committable at any time. **Committing staged files held by any active live agent is legal and expected**—do not unstage, reset, stash, or work around another live agent's staged files with `git commit --only`.
- `bb guard` permits any staged path held by a live attempt and refuses unheld or unmapped paths. When an agent violates the scratch-pad rule and leaks incomplete or broken work into the shared tree, the check/CI gate catches it and records a `ci.break.v1` event rather than hiding dirty state behind index tricks.

### No per-agent workspaces

For work on this repository, do not create Git worktrees, per-agent clones or branch workspaces for ordinary tasks, including packaging and handoff. Only an explicitly requested isolated experiment may use a disposable view. Independent clones used as distributed test fixtures are permitted and must clean up only their own data.

Try is explicit opt-in, outside the default flow. No claim, put, commit, delivery or handoff may acquire a hidden dependency on a try view. Exact-content verification is separate. Do not introduce a mandatory worktree per agent.

### What v0 implements

Read `protocol/v0.md` for the implemented subset.

- Claim leases, renew and claiming expired work are implemented.
- Automatic shared-file publication remains unimplemented; use standard Git and explicit coordination for source edits.
- Never improvise destructive shared-tree operations over another person's work.

## 7. Distributed authority must be explicit

Agents manage routine project work optimistically by default. Within an agreed
design they may coordinate, claim, edit, commit, verify, review and maintain the
board without seeking repeated permission. **Continuous rebase integration
(`CI-REBASE-1`):** once required checks pass, do not ask to merge; rebase onto
`origin/main`, rerun checks on the exact rebased commit, record the evidence,
and rebase-merge into `main` so trunk stays linear and continuously tested until
it breaks. A trusted commit has clear ownership, no secrets or unresolved
destructive conflict, and its required checks have run against that exact
rebased commit. Failed or unknown checks stay local until resolved. Never
force-push `main`. Whenever aggressive rebase-CI breaks, record a durable
`ci.break.v1` event (`CI-BREAK-1`) with `bb ci break` so failures stay auditable
and teach us where CI actually breaks.

Our selected assurance policy requires agreement when a design boundary changes;
small corrections within that boundary reuse it. Agents may resolve ordinary
implementation choices, but may not invent a human approval or turn an unrun
check into a pass. Historical audit failures remain failures; no recovery
baseline or waiver is implied by a later successful build.

If the review, exception or recovery rule is undefined, discuss and settle that
choice here or in the owning contract before enforcing it. Project policy should
make the choice visible instead of leaving agents to invent gates mid-task.

A name, role or progress message does not grant authority. An accepted claim belongs to an identifiable attempt. Revalidate authority at publication and reject an old attempt after takeover.

Record decisions, scope changes and responsibility transfers durably. Keep routine progress replaceable. Polling and ordinary Git transport are sufficient until measured requirements demonstrate otherwise; do not add a broker or coordinator service by habit.

Disconnected work remains local and provisional. A rejected push means re-read and re-evaluate. An unknown outcome means reconcile the operation receipt, not blindly repeat effects or force-push the board.

## 8. Evidence names the thing it proves

Test observable contracts and failure boundaries. Prefer a small end-to-end case over layers of tests that repeat implementation details. Every claimed guarantee needs evidence appropriate to its risk; a changed string does not need a theatrical test suite.

### Name the content, check and result

Name the exact content, check and result. A skip is not a pass. A local pass, delivered code and central acceptance are separate facts.

Exercise the negative case for guards: stale authority, competing updates, missing capability, interrupted publication and lost responses where relevant.

### Central evidence and check scope

For this development bundle, finish requires central combined-build evidence applicable to the delivered revision once the policy is implemented. Ordinary CI supplies that evidence; the board records it. This requirement is currently guidance, not an implemented gate.

Run the checks the change owes. Do not use repeated full-suite runs as a substitute for knowing the affected surface. Broaden testing when a change crosses a boundary or a failure gives a reason.

### Fast feedback

Follow [fast feedback at the right boundary](surface-policy.md#fast-feedback-at-the-right-boundary-se-feedback-1):

- instant commits;
- targeted push checks aiming below one minute;
- fast trunk integration builds;
- regression checks placed where failures can be caught earliest.

Feedback latency and learning are part of surface design.

## 9. Leave work easy to continue

A card should outlive its current worker. Preserve the base, draft, relevant published contents, pinned working-protocol revision and exact evidence at the agreed checkpoint boundary.

Never discard unique local work after a failed or unknown publication. Make cleanup part of the lifecycle: release claims, remove disposable views and retain what recovery still needs. Distinguish a local checkpoint from one accepted by the shared board.

The first recovery mechanism should be checkpoint-on-hand-back and restore-on-claim. Do not build a separate handoff service or continuous autosave system before those transitions work.

## 10. Make the next agent's understanding cheaper

Read the registered rules and existing interfaces before inventing new ones. Write a short decision where a future worker will find it. Update the contract, documentation and relevant example together when behavior changes.

State what is implemented, what was verified and what remains proposed. Do not describe the v1 design documents as fully implemented behavior. If a recurring failure reveals a missing rule, fix its contract and add a meaningful check where possible.

Choose ordinary implementation details within the agreed scope and keep moving. When a real interface dependency blocks progress, identify the missing agreement and continue independent work rather than silently bypassing the boundary.

We want agents to spend their effort on small useful changes, not navigating layers, reconstructing intent or repairing avoidable collisions. The design succeeds when the next worker can understand the surface, trust the evidence and continue the work.

## Related policies

- Use lowercase filenames for new project files, policies, documentation and generated artifacts. Do not introduce all-caps filenames.
- Preserve the complete [surface classification](surface-policy.md): culture, topology, shared things, typed flows and aspects. Use normal ecosystem tools under [language policy](language-policy.md); distinguish implemented gates from review-only rules.
- A source commit says what must now be true; a PR records the decision and observed user acceptance. Follow [delivery policy](delivery-policy.md). Keep contracts with their owners and historical decisions in Git, not duplicate ADR or review documents.
