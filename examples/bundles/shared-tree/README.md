# Shared-tree working protocol

An example opinionated bundle. It describes intended behavior; the scaffold cannot register or enforce it yet. Required capabilities are draft identifiers, not implemented features.

## Our choices

- One shared working tree per workspace. Finished edits are visible early.
- Small scratch spaces contain unfinished edits. No worktree per agent.
- Try is explicit opt-in and never a prerequisite for put, commit or delivery.
- Cards name outcomes and permitted modules. File and contract claims are separate.
- Use Git's machinery and existing test runners. Keep evidence tied to exact content.
- Checkpoint before hand-back. Recover through the board; preserve unique local bytes.
- Record meaningful decisions durably. Progress is replaceable and does not grant authority.

These choices are packaged here so another team can replace them with its own settings and procedures while using the same core protocol. Core safety constraints, such as rejecting stale authority and preserving accepted state, cannot be disabled by prompt text.

## How this becomes shared

The intended register operation validates this directory, writes it as a Git tree, attaches it to the board and selects its tree ID for a project in the same guarded commit. Claims pin that immutable revision. Agents read the registered contents, not whichever local copy happens to be newest.

A change to the project selection applies to new claims. Existing attempts stay on their pinned revision unless explicitly migrated. Acceptance names who selected the bundle; role labels and skill prose do not grant Git permissions.

Read the skills in manifest order. The commands they name describe future protocol operations, not runnable CLI syntax in this scaffold.
