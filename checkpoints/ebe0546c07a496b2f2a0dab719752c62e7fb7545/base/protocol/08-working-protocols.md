# 08 · Registered working protocols

A working-protocol bundle supplies project-selected policy settings and skills. It is data: registration never executes scripts, installs dependencies or grants a prompt new authority.

## Bundle format

A bundle is a directory with `manifest.json`, `settings.json` and explicit skill entry paths.

The manifest identifies:

- the bundle;
- its format version;
- compatible board-protocol major version;
- required policy capabilities;
- the ordered instructions agents should read.

### Path and field validation

- Paths must be relative, remain within the bundle, and name regular files.
- Reject traversal, absolute paths and symlink escapes.
- Clients validate required fields and mandatory capabilities before registration or use.
- Unknown descriptive fields may be preserved; unknown mandatory policies fail closed.

## Registration

1. Validate the bundle and its settings against supported policy capabilities.
2. Store its files in a Git tree using Git itself. That tree's object ID is the immutable revision, not a hand-maintained version string or a custom hash algorithm.
3. Attach that tree at `bundles/<tree-oid>/` in the board's next tree, keeping its contents reachable.
4. In the same commit, record the project's selected `working_protocol_tree`, acceptance actor and registration operation.
5. Publish through the normal guarded transition. Another clone can discover and retrieve the exact same settings and skills from Git.

## Pinning and selection

- Claims pin the selected bundle tree.
- Updating the project selection affects new claims; existing attempts keep their pinned revision until an explicit, validated migration.
- Core safety invariants cannot be weakened by a bundle.
- Retain pinned bundle trees while reachable work needs them.

## Enforcement versus instruction

Manifest capabilities identify machine-enforceable policies. Skill text explains procedures, judgment and examples; prose alone is not a machine guarantee.

An agent reads the registered bundle; a client checks its supported settings.

External bundles are untrusted project content, never permission to expose credentials or override the caller's authorization.

## Acceptance

- Register and retrieve a bundle from a fresh clone.
- Reject a missing required policy.
- Update the selection without silently changing active attempts.
- Verify retained revisions remain available for recovery.
