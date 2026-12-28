#!/usr/bin/env bash
# Generate either side as a standalone package, with independent FFI grants.
set -euo pipefail
side=client
case ${1:-} in
    --server) side=server; shift ;;
    --native) side=native; shift ;;
esac
if [[ $# -lt 1 ]]; then echo 'usage: assemble.sh [--server|--native] OUTPUT_DIR [PROTOCOL.xml ...]' >&2; exit 2; fi
root=$(cd "$(dirname "$0")" && pwd)
scanner=${WL_SCAN:-}
lib=$side
if [[ $side == native ]]; then lib=client; fi
core=${WAYLAND_XML:-}
if [[ -z $core ]]; then
    if ! data_dir=$(pkg-config --variable=pkgdatadir "wayland-$lib") || [[ -z $data_dir ]]; then
        echo "Could not find wayland-$lib development files with pkg-config." >&2
        exit 1
    fi
    core="$data_dir/wayland.xml"
fi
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
if [[ $side == native ]]; then
    i=0
    for file in "$core" "$@"; do
        "$scanner" "$file" | awk -f "$root/native/metadata.awk" > "$out/protocol_$i.blood"
        i=$((i+1))
    done
    "$scanner" --catalog "$core" "$@" | sed 's/^namespace wlgen$/namespace wlnative/' > "$out/catalog.blood"
    if [[ -z ${WL_SCAN:-} ]]; then unlink -- "$scanner"; fi
    trap - EXIT
    exit 0
fi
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
