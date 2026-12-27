#!/usr/bin/env bash
# Generate either side as a standalone package, with independent FFI grants.
set -euo pipefail
side=client
if [[ ${1:-} == --server ]]; then side=server; shift; fi
if [[ $# -lt 1 ]]; then echo 'usage: assemble.sh [--server] OUTPUT_DIR [PROTOCOL.xml ...]' >&2; exit 2; fi
root=$(cd "$(dirname "$0")" && pwd)
scanner=${WL_SCAN:-}
if ! data_dir=$(pkg-config --variable=pkgdatadir "wayland-$side") || [[ -z $data_dir ]]; then
    echo "Could not find wayland-$side development files with pkg-config." >&2
    exit 1
fi
core="$data_dir/wayland.xml"
if [[ ! -r $core ]]; then echo "Missing core protocol XML: $core" >&2; exit 1; fi
if [[ -n $scanner ]] && ! command -v "$scanner" >/dev/null; then
    echo "Scanner executable not found: $scanner" >&2
    exit 1
fi
out=$1
shift
for file in "$@"; do
    if [[ ! -f $file || ! -r $file ]]; then echo "Missing protocol XML: $file" >&2; exit 1; fi
done
mkdir -- "$out"
trap 'rm -rf -- "$out"' EXIT
if [[ -z $scanner ]]; then
    scanner="$(cd -- "$out" && pwd -P)/.wl-scan"
    (cd "$root/scan" && env -u BLOOD_DB blood build scan.main --release -o "$scanner")
fi
cp "$root/$side/"*.blood "$out/"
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
if [[ -z ${WL_SCAN:-} ]]; then unlink -- "$scanner"; fi
if [[ $side == server ]]; then
    # Preserve the standalone scanner's existing namespace. Split the two
    # assembled packages so a nested compositor can import them together.
    sed -i 's/^namespace wlgen$/namespace wlserver/' "$out"/*.blood
    sed -i 's/\bConnection\b/Server/g' "$out/files.blood" "$out/encode.blood" "$out/trace.blood"
fi
trap - EXIT
