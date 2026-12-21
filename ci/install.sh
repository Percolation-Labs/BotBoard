#!/bin/sh
# Source build or verified local binary archive. No downloads or privilege changes.
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
prefix="$HOME/.local"
archive=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --help|-h) echo 'Usage: install.sh [--prefix DIR] [--archive FILE]'; exit 0 ;;
    --prefix|--archive)
      [ "$#" -ge 2 ] || { echo 'Missing option value' >&2; exit 2; }
      if [ "$1" = --prefix ]; then prefix=$2; else archive=$2; fi
      shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
if [ -z "$archive" ]; then
  "$repo/ci/release.sh" pack "$work/packages" > "$work/package-path"
  archive=$(cat "$work/package-path")
fi
archive=$(CDPATH= cd -- "$(dirname -- "$archive")" && pwd)/$(basename -- "$archive")
[ -f "$archive.sha256" ] || { echo 'Missing archive.sha256' >&2; exit 2; }
if command -v sha256sum >/dev/null 2>&1; then actual=$(sha256sum "$archive" | cut -d' ' -f1)
else actual=$(shasum -a 256 "$archive" | cut -d' ' -f1); fi
expected=$(awk 'NR==1 {print $1}' "$archive.sha256")
[ "$actual" = "$expected" ] || { echo 'Checksum mismatch; nothing installed' >&2; exit 3; }
# Product archives have simple names, directories and regular files only.
tar -tzf "$archive" > "$work/names"
awk 'BEGIN {ok=1} /(^\/|(^|\/)\.\.?(\/|$)|[^A-Za-z0-9_.@\/-])/ {ok=0} END {exit !ok}' "$work/names" || { echo 'Unsafe archive path' >&2; exit 2; }
tar -tvzf "$archive" | awk 'substr($0,1,1)!="-" && substr($0,1,1)!="d" {bad=1} END {exit bad}' || { echo 'Archive links/special files refused' >&2; exit 2; }
mkdir "$work/extract"
tar -xzf "$archive" -C "$work/extract"
set -- "$work/extract"/*
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo 'Expected one package root' >&2; exit 2; }
payload=$1
platform=$(uname -s | tr '[:upper:]' '[:lower:]')-$(uname -m)
[ "$(cat "$payload/PLATFORM")" = "$platform" ] || { echo 'Unsupported package platform' >&2; exit 2; }
command -v git >/dev/null
reported=$("$payload/bin/bb" --version | sed -E 's/ \(build [0-9a-f]{12}\)$//')
[ "$reported" = "bb $(cat "$payload/VERSION")" ] || { echo 'Package version mismatch' >&2; exit 2; }
mkdir -p "$prefix/bin" "$prefix/libexec/botboard"
prefix=$(CDPATH= cd -- "$prefix" && pwd)
if [ -e "$prefix/bin/bb" ] || [ -L "$prefix/bin/bb" ]; then
  case "$(readlink "$prefix/bin/bb" || true)" in
    ../libexec/botboard/install.*/bin/bb) ;;
    *) echo 'Existing bb is not owned by this installer' >&2; exit 3 ;;
  esac
fi
slot=$(mktemp -d "$prefix/libexec/botboard/install.XXXXXX")
cp -R "$payload"/. "$slot/"
# Only the executable pointer switches; old versions remain available for recovery.
ln -s "../libexec/botboard/$(basename "$slot")/bin/bb" "$prefix/bin/.bb-new-$$"
mv -f "$prefix/bin/.bb-new-$$" "$prefix/bin/bb"
echo "Installed $prefix/bin/bb; docs: $slot/share/botboard/README.md"
