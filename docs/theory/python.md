# Surface engineering theory: Python

Python surfaces inherit every [general principle](readme.md), SE-1 to SE-18,
and are measured by the same aging hypotheses. This page explains what Python
changes and which extra principles follow. The operational rules are in
[python-policy.md](../../defaults/bundle/python-policy.md). Theory IDs here are
`TPY-n`, distinct from that policy's section IDs `PY-n`.

## What Python changes

Python has no compile-time access control. Every module is importable, a leading
underscore is a convention, and type annotations are not checked at run time.
Typing is mostly structural, and importing a module executes it. So Python
boundaries exist only if a gauge outside the language checks them (SE-16). An
agent that sees an attribute it can reach will reach it, since Hyrum's law
applies to private names too.

## Principles

### TPY-1 A Protocol is a contract only where conformance is checked

Refines SE-2 and SE-9. Realised by the policy's composition-site rule and PY-3.

Python's `typing.Protocol` matches implicitly: a class that has the members "is
said to implement the protocol". `@runtime_checkable` checks roughly for
attribute presence, not signatures or behaviour. A provider can drift from its
Protocol unnoticed until a consumer calls it. So assign the concrete provider
to the Protocol type at a typed composition site, run a strict checker over
providers, consumers and fakes, and run the same behavioural cases against the
fake and the real provider.

Signal: a deliberately incompatible provider is rejected at the assignment.

### TPY-2 Validate at the boundary because types are erased

Refines SE-2, SE-13 and SE-16. Realised by PY-1.

An annotation promises nothing at run time. Data crossing a module or process
boundary must be validated once, at entry, into a model that rejects unknown
fields and silent coercion. Strict boundary models are a poka-yoke: the
malformed value cannot be constructed, so no downstream module needs to
defend against it. Agents generating boundary code benefit most, because a
strict model turns a guess into an immediate, typed refusal.

Signal: rejected-input tests exist for every public model (H7).

### TPY-3 Importability is not permission

Refines SE-1, SE-3, SE-5 and SE-6. Realised by PY-3 (Import Linter).

Any Python module can import any other, including another package's private
helpers. Declare permitted dependencies and private-module rules in an import
contract and keep it aligned with `surfaces.json`. Import Linter supports
forbidden, layered, independence, protected and private-module contracts. It
sees import statements, not dynamic `importlib` calls, `getattr` lookups, monkeypatching or
shared files. Those crossings stay review items and must be named in the
surface inventory (surface-policy section 7).

Signal: undeclared crossings found per snapshot stays at zero (H8).

### TPY-4 Reaching around an interface is content coupling

Refines SE-6 and SE-4.

Monkeypatching a provider, reading another module's `_private` names or mutating
a shared module-level object are content and common coupling in Constantine's
terms. They are the cheapest way for an agent to make a test pass and the most
expensive to maintain. Inject the dependency instead. In tests, substitute
through the published Protocol.

Signal: rework traced to an undeclared dependency on private names (H6).

### TPY-5 Docstrings carry the behavioural contract

Refines SE-2 and SE-18. Realised by PY-2.

The next agent reads the docstring before the implementation, and Python's
signatures do not express errors, effects or invariants. A docstring states
accepted values, failures, side effects and mutation. The lint gate checks
structure only. Behavioural tests check that the promises hold.

Signal: context read per card (H2) falls when interface docstrings answer the
consumer's questions.

### TPY-6 Serialized form is a public interface

Refines SE-10 and SE-11. Realised by PY-4.

Field names, aliases, optional versus nullable, defaults and enum members are
observed by every consumer, so under Hyrum's law they are part of the contract.
Derive schemas from one authoritative model and treat a change to emitted JSON
as an interface change under the interface workflow.

Signal: interface churn and consumer rework per change (H5).

### TPY-7 Import has no effects

Refines SE-5 and SE-17.

Import executes module code. Configuration reads, connections or clocks at
import couple every consumer to the environment and make tests order-dependent.
Load configuration at the composition boundary. Pass clocks and clients in. A
pure core can be checked by any agent without fixtures. Realised by PY-5.

Signal: tests run in isolation without environment setup.

### TPY-8 The installed artifact is the baseline

Refines SE-11 and SE-12. Realised by PY-6.

A checkout-path import can pass while the installed wheel fails. Lock the
environment, build the wheel, install it in a clean environment and check
public imports and `py.typed` there. Record evidence against that exact commit
and lock.

Signal: post-finish failures caused by packaging (H7).

## Sources

Opened for this page, in addition to the [general sources](readme.md#sources):

- Python typing specification, [Protocols](https://typing.python.org/en/latest/spec/protocol.html).
- [Import Linter documentation](https://import-linter.readthedocs.io/en/stable/).
