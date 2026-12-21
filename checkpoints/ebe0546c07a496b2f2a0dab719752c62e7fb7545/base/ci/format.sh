#!/bin/sh
# Project-specific formatter gate; configuration/version live in .ocamlformat.
set -eu
cd "$(dirname "$0")/.."
find bin lib test \( -path bin/studio -o -name _build \) -prune -o \
  -type f \( -name '*.ml' -o -name '*.mli' \) -exec ocamlformat --check {} +
