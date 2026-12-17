# OCaml policy

Apply the [shared interface rules](language-policy.md).

Publish narrow .mli contracts with typed inputs, outputs and failures. Keep representation private and pure decisions separate from effects. Compile consumers with the provider and exercise behavioral contracts; compilation verifies compatibility, not every documented semantic promise.

Use project-pinned ocamlformat, compiler/interface checks and Dune tests. Keep size and complexity review explicit when no automated checker is selected; a build or formatter is not a complexity gate. Check the negative boundary relevant to each claimed guarantee.
