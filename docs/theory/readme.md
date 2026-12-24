# Surface engineering theory

This is the rationale behind BotBoard's working policies. It states which
engineering principles we rely on, where they came from, what changes when
many agents work in parallel, and how each one can be observed. The shipped
policies in [defaults/bundle](../../defaults/bundle/) are the operational
rules; this document explains why they exist. The protocol itself is defined
in [protocol/](../../protocol/README.md) and [the v0 contract](../../protocol/v0.md).

Language refinements: [Python](python.md), [OCaml](ocaml.md),
[TypeScript](typescript.md). Each inherits every principle here.

**Contents:** [The central claim](#the-central-claim) · [What changes with parallel agents](#what-changes-with-parallel-agents) · [Principles](#principles) · [Aging hypotheses](#aging-hypotheses) · [Relation to policy and protocol](#relation-to-policy-and-protocol) · [Sources](#sources)

## The central claim

Software ages. Owners stop adapting it, and people who do not understand its
design change it anyway (Parnas, "Software Aging"). Complexity grows unless
work is spent to contain it (Lehman's second law). The cost of each change then
rises: the interest on technical debt (Cunningham, via Fowler).

Parallel agents make both forces faster. They produce change at high volume.
Each attempt starts without memory of earlier ones, so every change is at risk
of being ignorant surgery.

Our claim is that surface engineering keeps the cost of a change roughly flat
as a codebase and its worker count grow. Surface engineering means explicit
module ownership, written contracts at every crossing, exact-identity evidence
and recoverable work. The claim is about total cost of ownership over many
changes, not speed on the first day. It is a hypothesis. The
[aging hypotheses](#aging-hypotheses) say how to falsify it.

## What changes with parallel agents

The classic principles were tuned for human teams. Their costs shift with agents:

| Factor | Human team | Many parallel agents |
| --- | --- | --- |
| Recording coordination | Expensive; meetings and documents decay | Cheap; every transition can be a Git commit |
| Context | Accumulates in people over years | Starts empty each attempt; reading is the main cost |
| Following written rules | Interpretive; gaps filled by judgement | Literal; the written contract is what is built |
| Rework | Expensive labour | Cheap to regenerate |
| Integration conflict | Expensive but negotiated socially | Expensive and repeated at machine speed |
| Ramp-up (Brooks) | Weeks | Minutes, if the needed context is small and findable |
| Review | Peer review scales with team | Human review bandwidth is the bottleneck |
| Variation | Individual style, slowly converging | High output variance between attempts |

Four consequences follow and recur below:

1. **Context is the scarce resource.** A principle earns its place if it
   reduces what an agent must read to change something safely.
2. **The contract is the specification of record.** Agents follow written
   text literally and depend on any behaviour they can observe, so an
   unwritten promise is either invented or broken.
3. **Prevent collisions rather than repair them.** Rework is cheap, but
   conflicting edits to one surface waste every participant's attempt.
4. **Spend human attention on decisions, not detection.** Machines check what
   they can; people review agreements and exceptions.

## Principles

Each principle has a statement, its origin, the adaptation for parallel agents,
how BotBoard expresses it today, and an observable signal. "Today" means the
implemented v0 client plus the shipped working policies. Policies are
cooperative instructions; bb does not enforce them unless stated.

### At a glance

| Theme | Principle | In one line | Measured by |
|---|---|---|---|
| Divide the system | [SE-1 Decompose by hidden decisions](#se-1-decompose-by-hidden-decisions) | Each module hides one hard or volatile decision | [H2](#h2-context-needed-per-card-stays-bounded) |
|  | [SE-5 Dependencies point toward stable policy](#se-5-dependencies-point-toward-stable-policy) | Depend toward stable policy, away from volatile detail | [H8](#h8-structure-does-not-erode) |
|  | [SE-6 Couple through narrow data, keep each unit cohesive](#se-6-couple-through-narrow-data-keep-each-unit-cohesive) | Pass narrow explicit data; keep each unit about one thing | [H4](#h4-collisions-are-refused-early-not-merged-late), [H8](#h8-structure-does-not-erode) |
|  | [SE-7 Shape the work graph like the module graph](#se-7-shape-the-work-graph-like-the-module-graph) | Cards follow module boundaries | [H3](#h3-changes-stay-local), [H5](#h5-interfaces-stabilise) |
|  | [SE-8 Coordination cost scales with crossings, not workers](#se-8-coordination-cost-scales-with-crossings-not-workers) | Add workers only where the surface separates | [H4](#h4-collisions-are-refused-early-not-merged-late) |
| Agree the crossings | [SE-2 Agree the contract before dividing the work](#se-2-agree-the-contract-before-dividing-the-work) | Write the interface before splitting provider and consumer work | [H5](#h5-interfaces-stabilise) |
|  | [SE-9 Any honest implementation of a contract is substitutable](#se-9-any-honest-implementation-of-a-contract-is-substitutable) | Any honest implementation of a contract can stand in | [H6](#h6-integration-rework-stays-low) |
|  | [SE-10 Evolve interfaces deliberately and with their consumers](#se-10-evolve-interfaces-deliberately-and-with-their-consumers) | Change interfaces through a recorded agreement with consumers | [H5](#h5-interfaces-stabilise) |
| Own and hold | [SE-3 One owner per shared thing; holding is temporary](#se-3-one-owner-per-shared-thing-holding-is-temporary) | Modules own; attempts only hold, temporarily | [H3](#h3-changes-stay-local) |
|  | [SE-4 Permission, holding and impact are different sets](#se-4-permission-holding-and-impact-are-different-sets) | What a card may change, holds and affects are different sets | [H6](#h6-integration-rework-stays-low) |
| Check | [SE-11 Every fact names its exact baseline](#se-11-every-fact-names-its-exact-baseline) | Evidence and rules name exact commits and trees | [H7](#h7-defects-are-caught-earlier-over-time) |
|  | [SE-12 Verify at the level that was specified, and record what was observed](#se-12-verify-at-the-level-that-was-specified-and-record-what-was-observed) | Check at the level that was specified; record what you saw | [H7](#h7-defects-are-caught-earlier-over-time) |
|  | [SE-13 Stop the line; make the wrong action impossible](#se-13-stop-the-line-make-the-wrong-action-impossible) | Refuse what breaks an invariant; fix causes early | [H4](#h4-collisions-are-refused-early-not-merged-late), [H7](#h7-defects-are-caught-earlier-over-time) |
|  | [SE-16 State tolerances and inspect with gauges](#se-16-state-tolerances-and-inspect-with-gauges) | Rules state ranges; independent gauges decide | [H8](#h8-structure-does-not-erode) |
|  | [SE-19 Sweep finite surface permutations up front](#se-19-sweep-finite-surface-permutations-up-front) | Sweep finite CLI, HTTP, auth and doc parameter matrices before release | [H7](#h7-defects-are-caught-earlier-over-time) |
| Deliver | [SE-14 Small batches, integrated often](#se-14-small-batches-integrated-often) | One outcome per card; integrate often | [H1](#h1-change-cost-stays-flat-as-the-codebase-grows) |
|  | [SE-15 Codes and standard parts govern the whole project](#se-15-codes-and-standard-parts-govern-the-whole-project) | Project-wide conventions are a written, pinned code | [H7](#h7-defects-are-caught-earlier-over-time) |
| Continue | [SE-17 Design for continuation](#se-17-design-for-continuation) | Unfinished work survives its worker | [H9](#h9-work-is-cheap-to-continue) |
|  | [SE-18 Keep knowledge beside what it governs](#se-18-keep-knowledge-beside-what-it-governs) | Knowledge lives beside what it governs | [H2](#h2-context-needed-per-card-stays-bounded), [H10](#h10-human-attention-per-card-falls) |


### SE-1 Decompose by hidden decisions

> Assign each module one difficult or volatile design decision and hide it behind an interface. A module is a responsibility assignment, not a step in the processing.

**Origin.** Parnas (1972) proposes beginning "with a list of difficult design decisions or design decisions which are likely to change", each module hiding one from the others. He expected three benefits: separate groups working "with little need for communication", drastic changes confined to one module, and studying the system one module at a time.

**Adaptation.** All three benefits are exactly the agent problem. The third matters most: an agent that can study one module plus the interfaces it uses has a bounded context cost, independent of repository size.

- **BotBoard today:** The registered project map assigns exact files to named modules. Cards name permitted modules. Optional `surfaces.json` declares each module's interface files and uses. Language policies require small public interfaces with private representation.
- **Signal:** Context needed for a card, measured as bytes of permitted files plus declared interfaces of used modules, stays bounded as the repository grows (H2).

### SE-2 Agree the contract before dividing the work

> Before a provider and its consumers are built in parallel, write the interface: operations, inputs, outputs, typed errors, invariants, effects and recovery. A signature alone is not a contract.

**Origin.** Design by contract (Meyer, 1986): preconditions oblige the client, postconditions oblige the supplier, invariants hold across calls. Interface control documents in systems engineering record units, limits, tolerances, protocols and responsibilities so separately built parts stay compatible. NASA treats interface definition and control as "crucial to successful programs".

**Adaptation.** An agent cannot ask the author what was meant once the author's attempt has ended. The contract has to be complete enough to implement against literally, and stored where the next attempt reads it.

- **BotBoard today:** Contract resources can be acquired on a card. The [interface workflow](../../defaults/bundle/interface-workflow.md) has consumers request changes and the holder review them. The holder publishes an exact projected contract as a checkpoint, and consumers build against those bytes before the provider exists. `surfaces.json` can attach clauses and check names to a module. The PLAN-1 skill requires agreement on contracts before implementation.
- **Signal:** Interface files change in a small, explicit set of cards. Consumer cards that adopt a projection finish against the real provider without renegotiating it (H5).

### SE-3 One owner per shared thing; holding is temporary

> Every file and every shared contract has exactly one owning module. An agent temporarily holds work and resources on behalf of an attempt; it never becomes the owner.

**Origin.** Configuration management identifies each configuration item uniquely and controls its changes (NASA SE Handbook 6.5, after SAE/EIA-649). ICDs assign responsibilities between interfacing parties. CODEOWNERS routes a change to the people responsible for the paths it touches.

**Adaptation.** Agents come and go every hour. Ownership must attach to the module, which persists, while authority attaches to an attempt, which can be identified, revalidated and released.

- **BotBoard today:** Every mapped file belongs to exactly one module, with no wildcards and no duplicate ownership. A claim creates an attempt; file and contract acquisitions belong to that attempt and are released on finish or hand-back. Conflicting acquisitions are refused. The `bb guard` commit check refuses staged paths that the agent's current attempt does not hold as file resources. It is a cooperative Git hook and can be bypassed.
- **Signal:** No finished card edits files outside its permitted modules without a recorded scope change (H3).

### SE-4 Permission, holding and impact are different sets

> Keep apart what a card may change, what its attempt currently holds and what its change can affect. Import access grants no write authority.

**Origin.** Interface management requires impact analysis before an approved interface changes (NASA 6.3; ICD practice). Hyrum's law: with enough users "all observable behaviors of your system will be depended on by somebody", so the impact set is larger than the declared contract.

**Adaptation.** Agents observe behaviour quickly and depend on it literally, so Hyrum's law arrives with few consumers rather than many. Impact must be named by consumers and shared resources, not inferred from edited files.

- **BotBoard today:** [03-surfaces](../../protocol/03-surfaces.md) defines the three sets. Cards carry permitted modules; resources show holdings; `surfaces.json` shows declared uses and used-by. The client does not compute impact and does not claim semantic independence.
- **Signal:** Integration rework traced to an undeclared consumer (H6).

### SE-5 Dependencies point toward stable policy

> Source dependencies point inward, from volatile details to stable decisions. Pure decisions take observations as inputs; clocks, storage, processes and networks sit behind ports at the edge.

**Origin.** Layered systems; hexagonal architecture (Cockburn, 2005): the application is driven equally "by users, programs, automated test or batch scripts" through ports, with adapters per device. The dependency rule (Martin, 2012): "source code dependencies can only point inwards".

**Adaptation.** A pure core can be tested without fixtures, which makes an agent's evidence cheap and repeatable. Fixed dependency direction also tells an agent which way it may reach without asking.

- **BotBoard today:** The client keeps protocol decisions in `lib/protocol` separate from Git and filesystem effects. `surfaces.json` format 1 rejects cyclic declared uses. Language policies name the ecosystem check for dependency direction (Import Linter, Dune library dependencies, a TypeScript dependency checker).
- **Signal:** Declared dependency graph stays acyclic; the number of observed crossings not in the declaration stays at zero (H8).

### SE-6 Couple through narrow data, keep each unit cohesive

> Modules exchange explicit data through parameters and typed records. They do not share globals, reach into internals or pass control flags. Each file does one related job.

**Origin.** Structured design (Stevens, Myers and Constantine, 1974; Yourdon and Constantine, 1979) ranked coupling from content and common (worst) to data (best). It ranked cohesion from coincidental, such as a "Utilities" class, to functional. These metrics were derived from practices that reduced maintenance cost.

**Adaptation.** Coupling decides how many agents must coordinate for one change. A shared utility file or central dispatcher makes unrelated agents queue for the same edit surface.

- **BotBoard today:** Shared caps in [language-policy.md](../../defaults/bundle/language-policy.md): 300 lines per file, 40 per function, complexity 10. The manifesto forbids catch-all utility modules and shared configuration bags. These are policy, not client gates.
- **Signal:** Files touched by more than one concurrent card (contention hot spots) stay rare and do not grow (H4, H8).

### SE-7 Shape the work graph like the module graph

> Allocate cards so that each card's surface is one module or a small connected set. Communication follows the interfaces.

**Origin.** Conway (1968): organisations "are constrained to produce designs which are copies of the communication structures of these organizations". The inverse Conway manoeuvre shapes teams toward the intended architecture (Fowler; DORA's loosely coupled teams).

**Adaptation.** With agents the organisation is redrawn on every card. That makes the inverse manoeuvre cheap: the coordinator decides the communication structure each time it cuts work. A card that spans many modules creates a broad, temporary organisation and the design will reflect it.

- **BotBoard today:** Cards name modules. The coordinator role, delegation messages and interface requests in the bundle route communication through current contract holders. Messages are durable board records.
- **Signal:** Modules per card stays small; cross-module cards correlate with interface changes, not with routine work (H3, H5).

### SE-8 Coordination cost scales with crossings, not workers

> Add workers only where the surface separates. Parallel speed-up is limited by shared surfaces, not by the number of agents.

**Origin.** Brooks (1975): "adding manpower to a late software project makes it later", because of ramp-up, communication overhead and limited divisibility. Conway notes possible communication paths grow as roughly half the square of headcount.

**Adaptation.** Agent ramp-up is short only when context is bounded (SE-1). Pairwise agent communication is replaced by one board, so communication grows with the number of crossings each card touches, not with headcount. Brooks's law returns wherever many cards share one surface.

- **BotBoard today:** One board ref is the coordination hub. `max_active_cards` (default 20) caps work in progress per project. File and contract claims serialise conflicting work explicitly instead of letting it collide.
- **Signal:** Throughput per agent and refusal rate as the agent count rises on the same codebase (H4).

### SE-9 Any honest implementation of a contract is substitutable

> Providers, fakes, projections and new versions are interchangeable only if they keep the contract: no stronger preconditions, no weaker postconditions or invariants, no new failure modes.

**Origin.** Liskov (1987) and Liskov and Wing (1994): properties provable of a type hold for its subtypes, including the history constraint. Meyer's subcontracting rule. Interchangeable parts: Blanc's muskets fitted with locks picked at random from a pile.

**Adaptation.** Parallel agents work against stand-ins: a projected interface, a test double, a previous version. Substitution is how consumers proceed before the provider exists, and it is safe only if the stand-in and the real provider face the same checks.

- **BotBoard today:** The interface workflow keeps projections distinguishable from the real provider. It forbids relabelling a projection-only pass as a real-provider pass. Language policies require fakes and providers to run the same behavioural cases.
- **Signal:** Consumers that passed against a projection then fail against the published provider (H6).

### SE-10 Evolve interfaces deliberately and with their consumers

> Declare the public interface. Change it through a recorded request, review, projection and publication. Coordinate breaking changes with every consumer; never let the last writer win.

**Origin.** Semantic Versioning requires a declared public API and makes released contents immutable. Consumer-driven contracts (Robinson, 2006) make consumers' actual expectations visible to the provider before a change ships. DORA's loosely coupled architecture limits supported API versions.

**Adaptation.** Many agents can request changes to one interface at the same moment. One current holder must serialise decisions while consumers keep working in parallel against an agreed projection.

- **BotBoard today:** Shipped as the [interface workflow](../../defaults/bundle/interface-workflow.md): `surface.request`, `surface.review`, `surface.adopt`, `surface.publish` and DELEGATE-1, built on cards, contract claims, checkpoints and messages. The message kinds are conventions, not client transitions.
- **Signal:** Ratio of interface-changing cards to consumer rework cards (H5).

### SE-11 Every fact names its exact baseline

> Evidence, rules and recovery points refer to immutable identities: a commit, a tree, a pinned bundle. A fact about "the latest" version is not a fact.

**Origin.** Configuration management baselines and status accounting (NASA 6.5): every stakeholder uses "identical data for development activities and decision-making". SemVer: once released, contents must not change.

**Adaptation.** Many agents change the tree concurrently. Without exact identity, a pass recorded by one agent is silently attached to code written by another. Content-addressed Git objects make exact identity free.

- **BotBoard today:** Evidence records card, attempt, exact commit, check name and outcome. A claim pins the bundle tree and finish policy for the attempt. Checkpoints are immutable trees. Operation receipts make retries idempotent.
- **Signal:** Every finished card's finish commit has matching passed evidence; no evidence names a moving ref (H7).

### SE-12 Verify at the level that was specified, and record what was observed

> Each specification has a check at the same level: interface clauses by contract tests, integration by an integrated build, acceptance by the card's stated outcome. Record the observation, not the intention. A skip is not a pass.

**Origin.** The V-model pairs each specification level with a verification level. Verification asks "are we building it right?" and validation "are we building the right thing?". Configuration status accounting and audits.

**Adaptation.** Agents report success fluently. Only an observed outcome bound to exact content distinguishes a pass from a claim. Human reviewers should read the agreement and the evidence, not re-derive it.

- **BotBoard today:** `bb check record` stores passed, failed or skipped against an exact commit. The default `verified` finish policy refuses finish without passed evidence for the finish commit. `central` requires a check named `central`. Evidence is attributed, not authenticated.
- **Signal:** Stage at which defects are found (H7).

### SE-13 Stop the line; make the wrong action impossible

> A transition that would violate an invariant is refused, not warned about. When a check fails, fix the cause at its earliest reliable stage and add the smallest check that would have caught it.

**Origin.** Toyota's jidoka: machines or workers stop the line on an abnormality so defects do not travel downstream; andon means "people need only respond when there is an abnormality". Shingo's poka-yoke prevents mistakes at the source rather than inspecting defects later.

**Adaptation.** At machine speed a defect copied into many cards costs more than a stop. Refusal is also the cheapest feedback for an agent: a typed error explains the violated rule at the moment it matters.

- **BotBoard today:** Out-of-scope acquisitions, conflicting claims, stale attempts, invalid identifiers, unknown formats and claims on live work are refused with typed exit codes. `bb guard` refuses a commit that stages unheld paths. A publication with an unknown outcome is reported as unknown with the retry ID. [SE-FEEDBACK-1](../../defaults/bundle/surface-policy.md#fast-feedback-at-the-right-boundary-se-feedback-1) turns failures into regression checks at the earliest boundary. The [optimistic trunk](../../defaults/bundle/surface-policy.md#optimistic-trunk-hypothesis-under-trial-not-yet-policy) trial narrows hard gates to what cannot be undone and measures how long a break stays exposed.
- **Signal:** Refusals concentrate early in a card's life; defects escape to later stages less often over time (H4, H7).

### SE-14 Small batches, integrated often

> One card delivers one observable outcome. Commit immediately, check affected surfaces on push, and integrate on trunk frequently.

**Origin.** Continuous integration (Fowler): integrate to mainline at least daily, because integration effort is non-linear ("twice as much code ... four times as long"). DORA: small batches give faster feedback; "any batch of code that takes longer than a week to complete and check is too big".

**Adaptation.** Agents can produce a week of human-scale change in an hour, so batch size must be bounded by the outcome, not by elapsed time. DORA also notes small batches counter the delivery instability that AI adoption brings.

- **BotBoard today:** Cards carry one acceptance. The delivery policy keeps commits instant and puts checks at push and trunk. The project WIP cap bounds active cards.
- **Signal:** Source churn per card stays small and flat over time (H1).

### SE-15 Codes and standard parts govern the whole project

> Project-wide conventions such as style, vocabulary, toolchain, naming and design language form a shared code. Every unit complies with it. It is not drawn as an edge between modules.

**Origin.** Building codes and standard components let many contractors build compatible work without negotiating each joint. Whitworth's standard screw threads let Penn assemble ninety marine engines in ninety days.

**Adaptation.** Agents do not converge on a style by working together, so the code must be written down, versioned and pinned. A culture fault such as formatting differs from a topology fault such as an illegal crossing and is reported separately.

- **BotBoard today:** The [surface policy](../../defaults/bundle/surface-policy.md) separates culture from topology. Culture lives in the registered bundle, which is immutable and pinned per attempt. Language policies select standard tools.
- **Signal:** Culture faults per card decline over a project's life (H7).

### SE-16 State tolerances and inspect with gauges

> Every rule that can vary states its acceptable range, and an independent check decides go or no-go. Exceptions name scope, owner, reason and a compensating check.

**Origin.** Engineering tolerances: "No machine can hold dimensions precisely to the nominal value", so specifications give limits and fits (ISO 286). Interchangeable manufacture relied on jigs, fixtures and gauges to check finished parts rather than custom fitting.

**Adaptation.** Agent output varies between attempts. Asking for "clean code" yields variance. A cap of 300 lines, complexity 10, strict typing or no `Any` at a boundary yields a measurable part that a gauge accepts or rejects.

- **BotBoard today:** Size and complexity caps and their exception rule in language-policy.md. Every claimed gate needs an observed negative case (surface-policy section 6). bb does not run gauges; it records their outcomes.
- **Signal:** Share of files and functions within caps stays flat as the codebase grows (H8).

### SE-17 Design for continuation

> Unfinished work must survive its worker. Any attempt can stop at a known boundary, and another can reconstruct its base, draft, rules and evidence without the original worker.

**Origin.** Parnas (1994): "designing for change is designing for success". Aging comes from ignorant surgery, and the remedy is to confine likely changes and keep design knowledge current. Lehman's conservation of familiarity: growth erodes understanding.

**Adaptation.** Every agent is a newcomer. Familiarity must be reconstructed from records each attempt, so recovery and briefing are routine operations, not emergencies.

- **BotBoard today:** Release captures an explicit scratch directory and source HEAD into an immutable checkpoint; restore exports it to a new private destination. `bb agent guide` derives a briefing from one board snapshot. Claims carry a lease. Expiry is forgiving: the holder keeps authority until another agent claims the card, which keeps the last checkpoint and evidence and releases the old attempt's resources. Policy, not protocol, sets the grace before challenging. Nothing expires or takes over automatically.
- **Signal:** Released cards finish without discarding the checkpoint (H9).

### SE-18 Keep knowledge beside what it governs

> A contract lives with its interface, a policy in the registered bundle, a decision in the commit or PR that made it. Correct obsolete text in place. History lives in Git, not in parallel reports.

**Origin.** Lehman's eighth law: evolution is a multi-loop feedback system. DORA (2021, 2023) links high-quality internal documentation to technical capability. Parnas lists out-of-date design knowledge as a cause of aging.

**Adaptation.** An agent reads what is near the code it changes and trusts it. Stale documentation is an instruction to do the wrong thing. Duplicated documentation doubles the reading cost and splits the truth.

- **BotBoard today:** [delivery-policy.md](../../defaults/bundle/delivery-policy.md): specification commits with clause references, ADR-shaped PRs and no review-round documents. Board messages are durable and replayable (PLAN-1 audit).
- **Signal:** Context read per card (H2) and human decisions per card (H10).

### SE-19 Sweep finite surface permutations up front

> Wherever an external surface has a finite parameter space—CLI flag combinations, HTTP routes and methods, query parameters, malformed payloads, auth surfaces, and documented flags or endpoints—sweep the permutation matrix up front as a fast mechanical gauge rather than testing only hand-picked happy paths.

**Origin.** Combinatorial testing, boundary-value analysis, and poka-yoke: silent flag ignores, partial-option footguns, missing input checks, and doc-to-binary drift cluster at parameter crossings that single examples miss.

**Adaptation.** Agents add flags, endpoints, and doc examples quickly across parallel cards and rarely test every rejected combination or check whether documentation still matches `--help` and live route parsers. A sub-second matrix gauge turns the entire class of parameter and doc-drift defects into immediate CI failures.

- **BotBoard today:** [test-policy.md](../../defaults/bundle/test-policy.md) TEST-10.
- **Signal:** Parameter, flag-interaction, and doc-drift defects caught on push rather than after release (H7).

## Aging hypotheses

These are falsifiable claims about cost of ownership over time. "Age" is the
ordinal number of finished cards in a project, not calendar time. Each
hypothesis compares epochs, for example cards 1–50 against 451–500, and a
control arm. In the control arm, the same task sequence is run by the same
agents with ad hoc coordination: no module map, claims or contracts.

Board history is `git log --first-parent refs/heads/botboard`. Each commit
carries `state.json` and `event.json` for one accepted operation. Source
history comes from the project repository. Commit dates and `observed_at` come
from the client's clock. Trust them only inside a controlled experiment harness.

| ID | Hypothesis |
|---|---|
| [H1](#h1-change-cost-stays-flat-as-the-codebase-grows) | Change cost stays flat as the codebase grows |
| [H2](#h2-context-needed-per-card-stays-bounded) | Context needed per card stays bounded |
| [H3](#h3-changes-stay-local) | Changes stay local |
| [H4](#h4-collisions-are-refused-early-not-merged-late) | Collisions are refused early, not merged late |
| [H5](#h5-interfaces-stabilise) | Interfaces stabilise |
| [H6](#h6-integration-rework-stays-low) | Integration rework stays low |
| [H7](#h7-defects-are-caught-earlier-over-time) | Defects are caught earlier over time |
| [H8](#h8-structure-does-not-erode) | Structure does not erode |
| [H9](#h9-work-is-cheap-to-continue) | Work is cheap to continue |
| [H10](#h10-human-attention-per-card-falls) | Human attention per card falls |

### H1 Change cost stays flat as the codebase grows

- **Metric:** Per finished card: source lines changed, files changed, claim-to-finish duration and agent tokens. Fit `log(cost)` against `log(repository size at finish)`.
- **Data:** Board claim/finish commits and dates; source diff between consecutive finish commits; harness token logs
- **Falsified if:** Slope is significantly above zero, or above the control arm's slope

### H2 Context needed per card stays bounded

- **Metric:** Bytes of permitted module files plus declared interfaces of used modules, as a share of the repository. Harness also logs files actually read.
- **Data:** Project map, `surfaces.json`, source tree at claim; harness logs
- **Falsified if:** Absolute context grows linearly with repository size

### H3 Changes stay local

- **Metric:** Share of finished cards whose source changes stay inside permitted modules' files. Modules per card.
- **Data:** Card modules, exact file map, source diff per card
- **Current experiment:** Studio reports a labelled proxy for cloned repositories: the share of source commits whose selected files all map to one declared group, split between training history and a six-month holdout. It excludes commits with unmapped files and does not claim to measure card scope compliance.
- **Falsified if:** Locality falls across epochs

### H4 Collisions are refused early, not merged late

- **Metric:** Refused acquisitions or claims per card; source merge conflicts per card; both against active agent count
- **Data:** Harness log of exit code 3 refusals; Git rebase/merge conflict logs
- **Current experiment:** Studio can count explicitly submitted `ci.break.v1` reports and use repeated cross-boundary changes to select likely coordination seams. It does not observe refused claims/acquisitions or infer conflicts from co-change; H4 is not yet directly measured.
- **Falsified if:** Rates rise with age or grow superlinearly with agent count

### H5 Interfaces stabilise

- **Metric:** Cards changing declared interface files, per epoch; consumer cards triggered per interface change
- **Data:** `surfaces.json` interface paths; source diffs; interface-workflow messages
- **Falsified if:** Interface churn does not decline, or consumer rework per change grows

### H6 Integration rework stays low

- **Metric:** Share of finished cards whose changed lines are modified or reverted by a fix card within the next 20 finished cards; failed evidence on later commits for the same check
- **Data:** Source blame across cards; board evidence
- **Current experiment:** Studio only reports a fix/revert subject heuristic and whether those commits touch files previously linked across a boundary. This is a candidate repair signal, not the H6 source-line rework measure.
- **Falsified if:** Rework share rises with age or exceeds control

### H7 Defects are caught earlier over time

- **Metric:** Failures by stage: push checks, trunk or `central`, post-finish. Culture faults versus topology faults.
- **Data:** Evidence check names and outcomes; CI logs
- **Falsified if:** Share caught after finish does not fall, or exceeds control

### H8 Structure does not erode

- **Metric:** Files and functions within caps; declared-graph cycles; undeclared observed crossings; maximum fan-in
- **Data:** Periodic source snapshots with language tools
- **Falsified if:** Any measure worsens monotonically across epochs

### H9 Work is cheap to continue

- **Metric:** Share of released cards whose next attempt finishes; extra duration and churn after restore versus uninterrupted cards
- **Data:** Release, claim and finish commits; checkpoint trees
- **Falsified if:** Restored cards cost more than twice uninterrupted ones, or this ratio grows

### H10 Human attention per card falls

- **Metric:** Human-authored messages, approvals and interventions per finished card
- **Data:** Board messages by actor; PR reviews
- **Falsified if:** Human load per card is flat or rising while the control arm's falls

Known measurement gaps in v0. Refusals produce no board commit, so H4 needs a
harness that logs client exit codes. Attempts do not record their source base
commit outside checkpoints, so H1 and H3 approximate per-card diffs using
consecutive finish commits. Agent token use is outside the protocol. Times
are self-reported by cooperating clients. Note these limits when you
report results.

The classic cost-of-change curve, in which late fixes cost far more, is often
attributed to Boehm (1981). Its empirical basis is disputed: Menzies et al. (2017),
studying 171 projects, found no consistent delayed-issue effect. We therefore
assume no curve and measure H1, H6 and H7 directly. Tornhill and Borg (2022)
report 15 times more defects and 124% longer resolution time in low-health
code across 39 codebases. This is the kind of effect H1 and H8 should detect
if structure erodes.

## Relation to policy and protocol

| Layer | Holds | Example |
| --- | --- | --- |
| Theory (this directory) | Why: principles and hypotheses | SE-6, H8 |
| Working policy ([defaults/bundle](../../defaults/bundle/)) | What to do: editable rules, pinned per attempt | 300-line cap, PY-3 |
| Protocol ([protocol/](../../protocol/README.md)) | What every client must preserve | Exact file ownership, evidence on exact commits |
| Client (`bb`) | What is enforced | Refused out-of-scope acquisition, verified finish |

A principle can be realised by policy without client enforcement. Do not
describe a policy rule as enforced unless the v0 contract says so.

## Sources

Pages opened while writing this document:

- D. L. Parnas, [On the Criteria To Be Used in Decomposing Systems into Modules](https://wstomv.win.tue.nl/edu/2ip30/references/criteria_for_modularization.pdf), CACM 1972.
- A. Colyer, [Software Aging](https://blog.acolyer.org/2014/10/14/software-aging/), summary of Parnas, ICSE 1994; bibliographic record [ICSE-1994-Parnas](https://bibtex.github.io/ICSE-1994-Parnas.html).
- M. Conway, [How Do Committees Invent?](https://www.melconway.com/Home/Committees_Paper.html), 1968.
- M. Fowler, [Conway's Law](https://martinfowler.com/bliki/ConwaysLaw.html).
- [Lehman's laws of software evolution](https://en.wikipedia.org/wiki/Lehman%27s_laws_of_software_evolution).
- M. Fowler, [Technical Debt](https://martinfowler.com/bliki/TechnicalDebt.html) and [Is High Quality Software Worth the Cost?](https://martinfowler.com/articles/is-quality-worth-cost.html).
- A. Tornhill and M. Borg, [Code Red: The Business Impact of Code Quality](https://arxiv.org/abs/2203.04374), 2022.
- T. Menzies et al., [Are Delayed Issues Harder to Resolve?](https://arxiv.org/abs/1609.04886), 2016/2017.
- [Design by contract](https://en.wikipedia.org/wiki/Design_by_contract); [Liskov substitution principle](https://en.wikipedia.org/wiki/Liskov_substitution_principle).
- I. Robinson, [Consumer-Driven Contracts](https://martinfowler.com/articles/consumerDrivenContracts.html), 2006.
- [Hyrum's Law](https://www.hyrumslaw.com/); [Semantic Versioning 2.0.0](https://semver.org/).
- [Coupling](https://en.wikipedia.org/wiki/Coupling_(computer_programming)) and [cohesion](https://en.wikipedia.org/wiki/Cohesion_(computer_science)).
- [Brooks's law](https://en.wikipedia.org/wiki/Brooks%27s_law).
- [Interface control document](https://en.wikipedia.org/wiki/Interface_control_document); NASA SE Handbook [6.3 Interface Management](https://www.nasa.gov/reference/6-3-interface-management/) and [6.5 Configuration Management](https://www.nasa.gov/reference/6-5-configuration-management/).
- [V-model](https://en.wikipedia.org/wiki/V-model); [engineering tolerance](https://en.wikipedia.org/wiki/Engineering_tolerance); [interchangeable parts](https://en.wikipedia.org/wiki/Interchangeable_parts).
- Toyota, [Toyota Production System](https://global.toyota/en/company/vision-and-philosophy/production-system/); [poka-yoke](https://en.wikipedia.org/wiki/Poka-yoke).
- A. Cockburn, [Hexagonal Architecture](https://alistair.cockburn.us/hexagonal-architecture/), 2005; R. Martin, [The Clean Architecture](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html), 2012.
- GitHub, [About code owners](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners).
- DORA, [research overview](https://dora.dev/research/), [loosely coupled teams](https://dora.dev/capabilities/loosely-coupled-teams/), [working in small batches](https://dora.dev/capabilities/working-in-small-batches/) and [software delivery metrics](https://dora.dev/guides/dora-metrics-four-keys/).
- M. Fowler, [Continuous Integration](https://martinfowler.com/articles/continuousIntegration.html).
- Potvin and Levenberg, [Why Google Stores Billions of Lines of Code in a Single Repository](https://research.google/pubs/why-google-stores-billions-of-lines-of-code-in-a-single-repository/) (abstract only; the full article was not retrieved).
