#!/usr/bin/env bash
# Generate either side as a standalone package, with independent FFI grants.
set -euo pipefail
side=client
if [[ ${1:-} == --server ]]; then side=server; shift; fi
if [[ $# -lt 1 ]]; then echo 'usage: assemble.sh [--server] OUTPUT_DIR [PROTOCOL.xml ...]' >&2; exit 2; fi
root=$(cd "$(dirname "$0")" && pwd)
scanner=${WL_SCAN:-"$root/wl-scan"}
core="$(pkg-config --variable=pkgdatadir wayland-${side})/wayland.xml"
out=$1
shift
mkdir -- "$out"
trap 'rm -rf -- "$out"' EXIT
cp "$root/$side/"* "$out/"
cp "$root/LICENSE" "$out/LICENSE"
# Both packages expose one service. Keep the same memory imports in each.
sed -e "/^    \/\/ @memory$/r $root/shared/memory.inc" -e '/^    \/\/ @memory$/d' \
    "$root/$side/native.blood" > "$out/native.blood"
cp "$root"/shared/*.blood "$out/"
i=0
for file in "$core" "$@"; do
    "$scanner" "--$side" "$file" > "$out/protocol_$i.blood"
    i=$((i+1))
done
"$scanner" --catalog "$core" "$@" > "$out/catalog.blood"
if [[ $side == server ]]; then
    # Preserve the standalone scanner's existing namespace. Split the two
    # assembled packages so a nested compositor can import them together.
    sed -i 's/^namespace wlgen$/namespace wlserver/' "$out"/*.blood
    sed -i 's/\bConnection\b/Server/g' "$out/files.blood" "$out/encode.blood"
fi
trap - EXIT
