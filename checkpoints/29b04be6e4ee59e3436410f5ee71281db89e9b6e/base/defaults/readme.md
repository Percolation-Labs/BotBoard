# Shipped project defaults

This directory holds the defaults embedded in bb and copied into new projects.

## Contents

| Path | Role |
| --- | --- |
| [start.md](start.md) | Supplies the fresh init prompt, generated agent guidance and .botboard/README.md. |
| [audit script](../examples/plan-audit/audit.py) | Optional; embedded separately and copied into .botboard/audit.py. |
| `bundle/` | The canonical working-protocol bundle embedded in bb and copied by `bb init` into a project's `.botboard/bundle/`. |

Neither start.md nor the audit script requires a checkout at runtime.

In the bundle:

- Python rules live in [python-policy.md](bundle/python-policy.md).
- [language-policy.md](bundle/language-policy.md) selects the language-specific files.
- The bundle manifest lists the agent entrypoints.

## Changing a project's rules

Edit the project copy to choose local rules, then run `bb project configure`. Existing projects and active attempts retain their selected rules; updating bb does not overwrite their policy files.

## Related directories

- The development agreement in `.botboard/working-protocol/` governs building bb itself.
- `examples/` contains demonstrations and alternative bundles, not the source of these defaults.

Keep build embedding, scaffold file ownership and packaging aligned with this directory.
