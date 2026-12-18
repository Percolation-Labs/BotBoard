# V1 destination: fill the agreed gaps

This is the bounded destination for the first usable protocol, not a claim of implementation. It lists the required v1 outcomes, the operating assumptions, what stays outside v1 and what counts as complete.

## Labels

- Draft 0.1 names the current documents; v1 names the first complete outcome.
- Do not infer a wire-version bump from this label.
- [Contract closure](contract-closure.md) lists remaining details to settle before dependent runtime code.

## Contractive work

Contractive work reduces the distance to this destination. Each implementation card names:

- a requirement below;
- an interface;
- observable acceptance;
- its failure case.

It closes that requirement without adding a new subsystem. A newly discovered ambiguity is repaired in the existing contract and recorded in the change, not hidden in code.

Routine design choices remain autonomous; expanding this destination is a separate explicit scope decision.

## One complete user journey

From a fresh installation, two workspaces using one Git remote can discover the same project, surface map and pinned working instructions.

Agents can:

- name work;
- acquire responsibility;
- edit privately;
- publish finished changes into their shared local workspace;
- verify exact contents;
- deliver using Git;
- finish only under the selected evidence policy;
- communicate needs;
- recover a handed-back checkpoint on another machine;
- see the difference between local progress and accepted state.

This works without worktrees, a server, a broker or P8 installed.

### Workspaces and machines

Each machine has its own shared workspace; “shared tree” does not mean a network filesystem shared by every machine. Independent clones model separate machines. Within one workspace agents coordinate over the existing tree and index rather than creating per-agent worktrees.

## Required outcomes

| ID | Required observable outcome | Contract / evidence |
| --- | --- | --- |
| V1-01 | Initialize or inspect the configured board; reject foreign or incompatible state | Wire layout, guarded initialization and round-trip retrieval |
| V1-02 | Register project, source identity, complete surface map and immutable working bundle | Exact bundle retrieval; unsupported required capability rejected |
| V1-03 | Register/rename an agent without changing identity or granting authority by role | Identity and stale-attempt rejection |
| V1-04 | Create, wait, resume, park, reopen and finish small cards | Allocation transitions and illegal-state rejection |
| V1-05 | Claim/renew/take over an attempt and acquire/release file or contract resources | Exactly one accepted holder; stale candidate refused |
| V1-06 | Inspect permitted, held and impact surfaces; extend scope explicitly | No authority from imports; conflicting contract changes refused |
| V1-07 | Read, validate, publish and reconcile every mutation through one transition path | Stable receipts; competing writers and lost response |
| V1-08 | Open private drafts and put coherent edits into the shared tree safely | Base conflict and interrupted effects; default flow needs no try view |
| V1-09 | Bind verification and delivery records to exact source contents | Changed bytes invalidate applicability; skipped is not passed |
| V1-10 | Checkpoint on hand-back and restore on a new claim across machines | Reachable bytes, pinned bundle and newer shared files preserved |
| V1-11 | Send addressed durable needs/decisions/acknowledgments and resume reading | At-least-once replay; read is distinct from acted-on |
| V1-12 | Release resources and clean disposable local state at lifecycle boundaries | No unique draft loss, no stale locks after ended work |
| V1-13 | Inspect current work, responsibility, evidence, messages and uncertainty | Read-only status; current-state lookup rather than full replay |
| V1-14 | Install the tested client and example bundle from a versioned package | Release acceptance on each advertised target |

### Central combined-build evidence

Project-selected delivery policy may require evidence from a central combined build. The core records provider, source content and outcome; it does not become a build runner.

Local verification, Git delivery, central acceptance and card completion remain different facts.

Our development bundle requires combined-build evidence for the delivered revision before finish once this policy is implemented. Ordinary CI can provide it; P8's build refs, merge automation and bisect service are not required.

## Included operating assumptions

### Trust model

Trusted cooperating clients share Git repository access. Git access is not per-agent authorization; a malicious writer can forge board records.

The system provides coordination and detectable invalid transitions under that trust model, not a multi-tenant security boundary. No protocol can prevent a process with filesystem access from editing bytes behind the client.

### Authority and uncertainty

Remote acceptance is the authority point. Offline activity is provisional.

- Same-workspace file/index effects require local exclusion, base checks and reconciliation; lease timestamps alone cannot fence filesystem writes.
- On remote uncertainty, retain local state and reconcile before further shared effects.

Claim clock rules are a named closure obligation, not an assumed solved distributed lock.

## Outside v1

- Mandatory or automatic worktrees; optional `try` implementation itself is deferred.
- Signal refs, real-time presence, push notification services, autonomous agent scheduling.
- Multi-board transactions, sharding, receipt compaction, continuous autosave.
- A custom Git implementation, build system, language-pack framework or hosting service.
- P8 compatibility/import, agent-principal security, arbitrary binary-file merging.
- A graphical board application. The CLI/status contract and static explanatory artifact are sufficient.

| In v1 | Not in v1 |
| --- | --- |
| Durable messaging | Replaceable signals |
| Exact evidence | A built-in verifier framework |

Standard Git remains available; restrictions apply only to the shared state whose coordination guarantee they protect.

## Definition of complete

The [acceptance matrix](../test/v1-acceptance.md) assigns a positive and failure observation to every V1 row.

V1 is complete when:

- every V1 row has a settled contract, implemented public interface and observed acceptance with a failing negative case where a guard is claimed;
- a clean two-workspace journey exercises registration through handoff and finish using the installed client;
- documentation describes actual commands and errors;
- no closure item remains unresolved for shipped behavior.

No placeholder, empty test or successful compilation substitutes for that evidence.

### Scope changes

A v2 insight may improve this destination through a recorded scope change; it cannot silently become a prerequisite for finishing v1. Keep the [P8 lessons](p8-compatibility.md) and [closure register](contract-closure.md) alongside the implementation plan.
