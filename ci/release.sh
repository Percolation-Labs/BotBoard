#!/bin/sh
# Local exact-source packaging only; hosted publication remains disabled.
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
case "${1:-}" in
  --help|-h) echo 'Usage: release.sh pack OUT | sums OUT'; exit 0 ;;
  pack|sums) [ "$#" -eq 2 ] || { echo 'Expected output directory' >&2; exit 2; } ;;
  *) echo 'Hosted publication/promotion is not implemented.' >&2; exit 2 ;;
esac
mkdir -p "$2"
out=$(CDPATH= cd -- "$2" && pwd)
sha() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi; }
if [ "$1" = sums ]; then
  (cd "$out"; for asset in botboard-*.tar.gz; do [ -f "$asset" ]; sha "$asset"; done) > "$out/SHA256SUMS"
  exit 0
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
# Private index snapshots the explicit product allowlist, including local edits.
export GIT_INDEX_FILE="$work/index"
git -C "$repo" read-tree --empty
git -C "$repo" add -- README.md license AGENTS.md PROTOCOL.html VERSION dune-project botboard.opam .ocamlformat bin lib protocol docs defaults examples test ci .botboard
source_tree=$(git -C "$repo" write-tree)
unset GIT_INDEX_FILE
mkdir "$work/source"
git -C "$repo" archive "$source_tree" | tar -xf - -C "$work/source"
(cd "$work/source"; dune build --profile release) >&2
command -v npm >/dev/null || { echo 'npm is required to bundle BotBoard Studio' >&2; exit 2; }
(cd "$work/source/bin/studio"; npm ci --no-audit --no-fund; npm run build; dune build --root . --profile release server/main.exe) >&2
version=$(cat "$work/source/VERSION")
case "$version" in *[!0-9.]*|'') echo 'Invalid release version' >&2; exit 2 ;; esac
platform=$(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m)
name="botboard-$version-$platform"
mkdir -p "$work/$name/bin" "$work/$name/share/botboard"
cp "$work/source/_build/default/bin/main.exe" "$work/$name/bin/bb"
"$work/$name/bin/bb" --version | grep -Eq "^bb $version \(build [0-9a-f]{12}\)$"
cp "$work/source/VERSION" "$work/$name/"
printf '%s\n' "$platform" > "$work/$name/PLATFORM"
printf 'source_tree=%s\nocaml=%s\ndune=%s\nnode=%s\nnpm=%s\n' \
  "$source_tree" "$(ocamlc -version)" "$(dune --version)" "$(node --version)" "$(npm --version)" > "$work/$name/BUILD"
for item in .ocamlformat README.md license AGENTS.md PROTOCOL.html protocol docs defaults examples .botboard lib bin test ci; do cp -R "$work/source/$item" "$work/$name/share/botboard/"; done
mkdir -p "$work/$name/share/botboard/studio/server"
cp "$work/source/bin/studio/_build/default/server/main.exe" "$work/$name/share/botboard/studio/server/main"
cp -R "$work/source/bin/studio/dist" "$work/$name/share/botboard/studio/dist"
rm -rf "$work/$name/share/botboard/bin/studio/node_modules" \
  "$work/$name/share/botboard/bin/studio/_build" \
  "$work/$name/share/botboard/bin/studio/dist"
sh "$work/source/ci/bundle-runtime.sh" \
  "$work/$name/share/botboard/studio/server/main" \
  "$work/$name/share/botboard/studio/lib"
git -C "$repo" archive "$source_tree" | gzip > "$work/$name/source.tar.gz"
[ ! -e "$out/$name.tar.gz" ] || { echo 'Refusing to replace existing package' >&2; exit 3; }
tar -czf "$out/$name.tar.gz" -C "$work" "$name"
(cd "$out"; sha "$name.tar.gz") > "$out/$name.tar.gz.sha256"
echo "$out/$name.tar.gz"
