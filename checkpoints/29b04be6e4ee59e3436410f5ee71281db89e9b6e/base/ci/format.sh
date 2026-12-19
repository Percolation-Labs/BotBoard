#!/bin/sh
# Project-specific formatter gate; configuration/version live in .ocamlformat.
set -eu
cd "$(dirname "$0")/.."
find bin lib test -type f \( -name '*.ml' -o -name '*.mli' \) -exec ocamlformat --check {} +
