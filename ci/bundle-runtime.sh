#!/bin/sh
# Copy non-system shared libraries beside a packaged executable and rewrite its lookup paths.
set -eu
[ "$#" -eq 2 ] || { echo 'Usage: bundle-runtime.sh EXECUTABLE LIBRARY-DIR' >&2; exit 2; }
binary=$1
library_dir=$2
platform=$(uname -s)
mkdir -p "$library_dir"
# Dune outputs and copied system libraries can be read-only. Patch only our payload.
chmod u+w "$binary"
is_system() {
  path=$1
  base=${path##*/}
  case "$platform:$path" in
    Darwin:/usr/lib/*|Darwin:/System/Library/*|Darwin:@*) return 0 ;;
  esac
  case "$platform:$base" in
    Linux:ld-linux*|Linux:libc.so*|Linux:libm.so*|Linux:libdl.so*|Linux:libpthread.so*|Linux:librt.so*|Linux:libresolv.so*|Linux:libutil.so*) return 0 ;;
  esac
  return 1
}
dependencies() {
  case "$platform" in
    Darwin) otool -L "$1" | awk 'NR > 1 {print $1}' ;;
    Linux) ldd "$1" | awk '$2 == "=>" && $3 ~ /^\// {print $3} $1 ~ /^\// {print $1}' ;;
    *) echo "Unsupported runtime platform: $platform" >&2; exit 2 ;;
  esac
}
queue=$(mktemp)
seen=$(mktemp)
trap 'rm -f "$queue" "$seen" "$queue.next" "$queue.deps"' EXIT HUP INT TERM
printf '%s\n' "$binary" > "$queue"
while [ -s "$queue" ]; do
  item=$(sed -n '1p' "$queue")
  sed '1d' "$queue" > "$queue.next"
  mv "$queue.next" "$queue"
  dependencies "$item" > "$queue.deps"
  while IFS= read -r dependency; do
    [ -n "$dependency" ] || continue
    is_system "$dependency" && continue
    name=${dependency##*/}
    grep -Fxq "$name" "$seen" && continue
    [ -f "$dependency" ] || { echo "Missing runtime library: $dependency" >&2; exit 2; }
    cp -L "$dependency" "$library_dir/$name"
    chmod u+w "$library_dir/$name"
    printf '%s\n' "$name" >> "$seen"
    printf '%s\n' "$dependency" >> "$queue"
  done < "$queue.deps"
done
case "$platform" in
  Darwin)
    for library in "$library_dir"/*; do
      [ -f "$library" ] || continue
      name=${library##*/}
      install_name_tool -id "@rpath/$name" "$library"
      dependencies "$library" > "$queue.deps"
      while IFS= read -r dependency; do
        name=${dependency##*/}
        if [ -f "$library_dir/$name" ]; then
          install_name_tool -change "$dependency" "@loader_path/$name" "$library"
        fi
      done < "$queue.deps"
      codesign --force --sign - "$library"
    done
    dependencies "$binary" > "$queue.deps"
    while IFS= read -r dependency; do
      name=${dependency##*/}
      if [ -f "$library_dir/$name" ]; then
        install_name_tool -change "$dependency" "@executable_path/../lib/$name" "$binary"
      fi
    done < "$queue.deps"
    codesign --force --sign - "$binary"
    ;;
  Linux)
    command -v patchelf >/dev/null || { echo 'patchelf is required to bundle Linux runtime libraries' >&2; exit 2; }
    patchelf --set-rpath '$ORIGIN/../lib' "$binary"
    for library in "$library_dir"/*; do
      if [ -f "$library" ]; then patchelf --set-rpath '$ORIGIN' "$library"; fi
    done
    ;;
esac
