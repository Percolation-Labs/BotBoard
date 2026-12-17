# BotBoard's own working protocol

This directory holds the working-protocol bundle selected for developing BotBoard itself. It is project policy, separate from the general protocol and from the reusable examples.

Read the [development manifesto](working-protocol/MANIFESTO.md) first. The manifest lists the skills in reading order; the settings make our intended defaults inspectable.

These are active repository instructions through `AGENTS.md`. They are not yet a board registration: this richer bundle requires v1 capabilities that the v0 client intentionally rejects. When those capabilities exist, validate and publish this directory as an immutable Git tree, select it for the BotBoard project, and pin that revision on claims. Do not invent a bundle object ID or report a registration that has not happened.

Until then, use ordinary Git and explicit coordination with collaborators. Do not invoke future BotBoard commands as if implemented. The runnable subset is documented in `protocol/v0.md`; the v0 example bundle can be registered today.
