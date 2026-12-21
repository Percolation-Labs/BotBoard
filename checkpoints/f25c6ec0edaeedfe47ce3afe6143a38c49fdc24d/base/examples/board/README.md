# Illustrative board records

These are proposed JSON shapes, not a complete schema or accepted board history. Angle-bracket values are placeholders.

## Files

| File | Illustrates |
| --- | --- |
| `project.json` | Selects the working protocol. |
| `card.json` | Pins that revision for an active attempt. |
| `event.json` | Illustrates registration. |

## Using them

Registration must replace placeholders with real Git object IDs and validate the entire operation. The corresponding accepted tree must actually contain the bundle under `bundles/<tree-oid>/`.
