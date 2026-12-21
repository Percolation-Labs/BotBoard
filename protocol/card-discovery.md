# Find and resume unfinished work

CARD-DISCOVERY-1 extends the v0 claim-liveness contract with a read-only list and
an explicit way to recover the current attempt. It adds no automatic renewal,
resource acquisition or workflow approval.

## Journey and ownership

```text
card list -> one accepted snapshot -> filtered cards + next-command hints
card claim -> normal guarded mutation -> existing live attempt or ordinary claim
                                        -> durable operation receipt
```

`Card_listing` owns list parsing and presentation. `Transition` owns claim
decisions. Existing lease and receipt machinery remains authoritative. The CLI
routes the list adapter; it does not implement a second claim decision.

## List interface

```text
bb card list PROJECT [--state open|doing|waiting|done|unfinished|all]
                     [--agent ID] [--module NAME]
```

The default state filter is `unfinished`. Filters combine with AND and may
appear in any order. A repeated or unknown option is invalid. Unknown projects,
agents and modules are errors with the offending name; a valid empty result is
an empty list. The agent filter selects cards with that current holder; it does
not claim that an open card belongs to that agent. The module filter selects
membership in the card's declared modules. Results sort by card ID.

`Card_listing.run : string list -> Json.t option` handles this command and returns
`None` for other commands. It reads one `Client.snapshot`. The result contains
`authority`, `board_commit`, `project` and `cards`. Each entry contains the normal
encoded `card` plus `next_command`, an argv template or null. Existing card fields
carry status, holder, attempt, reason and policy pins; no alternate card schema
is introduced.

For an open card the suggestion is `bb card claim PROJECT CARD <agent>`; for an
expired current holder it is explicit renewal; for waiting work it is resume;
for active work it is `bb check run ... <check> -- <command>`. Completed work has
no suggested command. Placeholders require inspection and replacement. A hint
does not assert that a later mutation will succeed or that a check has run.
Listing writes neither source nor board state.

## Claim contract

For a Doing or Waiting card, a claim by its own holder before lease expiry
returns the existing encoded card without changing domain state. The attempt,
status, reason, model, pinned bundle and policy, lease expiry, checkpoint and all
resource holds remain intact. A legacy holding without a lease likewise returns
unchanged for its own holder; it gains no lease through this operation.

The guarded mutation still records the new operation receipt. Its top-level
`operation_id` identifies that receipt. The attempt to use in subsequent holder
commands is **`result.holding.attempt`**, which may predate the receipt. Retrying
an identical operation ID returns its original receipt under the existing
receipt contract, even after later work changes the card.

At `now >= expires_at`, an ordinary claim by any agent, including the previous
holder, creates a fresh attempt and removes the old holds. A different agent
cannot claim unexpired work. A Done card still refuses claim. Explicit renew
remains the way to extend the current attempt; explicit resume remains the way
to move waiting work back to Doing.

Concurrent own-agent claims can all succeed while returning the same holding.
They must not replace the original attempt. Competing agents still race through
the existing guarded publication boundary; no list result reserves work.

## Acceptance boundaries

Native regression coverage uses real Git-backed client mutations and the list
adapter. It checks unchanged holds, Waiting state, lease and model pins on own
claim; ordinary competitor refusal; exact expiry takeover; legacy no-lease
behavior; receipt replay; combined filters; invalid filters; stable ordering;
and no list writes. Concurrent publication coverage must distinguish repeated
claims by one agent from competing claims by different agents.

The listing and claim changes do not waive planning, finish or evidence rules.
Historical invalid events remain visible to strict audit.
