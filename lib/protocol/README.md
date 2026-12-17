# Pure protocol boundary

`Domain` owns typed v0 records, resource kinds, check outcomes and policies. `Action` owns named mutation inputs. `Transition` makes pure decisions and typed failures; it performs no Git, clock or filesystem IO.

`Codec` retains the v0 JSON representation. Decode passes through `State_validate`, which checks unique identities, reference integrity, legal holding/state combinations, current resource scope, claim-receipt bindings, historical evidence references and receipt identities. The client also validates candidate state before publication. Historical evidence and pinned agreements need not equal the project's current selection.

Validation establishes consistency, not authenticity or Git object existence. Cooperating clients still share Git authority. See `protocol/v0.md` for the executable contract. V1 types are added only with their first real behavior.
