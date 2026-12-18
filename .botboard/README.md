# BotBoard's own working protocol

This directory holds the working-protocol bundle selected for developing BotBoard itself. It is project policy, separate from the general protocol and from the reusable examples.

## Where to start

- Read the [development manifesto](working-protocol/MANIFESTO.md) first.
- The manifest lists the skills in reading order.
- The settings make our intended defaults inspectable.

## Registration status

These are active repository instructions through `AGENTS.md`. They are not yet a board registration: this richer bundle requires v1 capabilities that the v0 client intentionally rejects.

When those capabilities exist:

1. Validate and publish this directory as an immutable Git tree.
2. Select it for the BotBoard project.
3. Pin that revision on claims.

Do not invent a bundle object ID or report a registration that has not happened.

## Until then

- Use ordinary Git and explicit coordination with collaborators.
- Do not invoke future BotBoard commands as if implemented.
- The runnable subset is documented in `protocol/v0.md`; the v0 example bundle can be registered today.
