#!/usr/bin/env bash
# Compare generated declarations only. Never execute code from the other tree.
set -euo pipefail
if (( $# != 2 )); then echo 'usage: tests/compare-bwl.sh BWL_CHECKOUT EXTRA_XML_DIR' >&2; exit 2; fi
bwl=$(realpath "$1")
extra=$(realpath "$2")
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LC_ALL=C
protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)
files=("$protocols/staging/ext-foreign-toplevel-list/ext-foreign-toplevel-list-v1.xml"
       "$protocols/staging/ext-image-capture-source/ext-image-capture-source-v1.xml"
       "$protocols/staging/ext-image-copy-capture/ext-image-copy-capture-v1.xml"
       "$protocols/stable/linux-dmabuf/linux-dmabuf-v1.xml"
       "$protocols/unstable/text-input/text-input-unstable-v3.xml"
       "$protocols/stable/viewporter/viewporter.xml"
       "$protocols/unstable/xdg-decoration/xdg-decoration-unstable-v1.xml"
       "$protocols/stable/xdg-shell/xdg-shell.xml"
       "$extra/virtual-keyboard-unstable-v1.xml"
       "$extra/wlr-screencopy-unstable-v1.xml"
       "$extra/wlr-virtual-pointer-unstable-v1.xml")
(cd scan && blood build scan.main --release -o "$tmp/scan")
export WL_SCAN="$tmp/scan"
./assemble.sh "$tmp/wlgen" "${files[@]}"
./assemble.sh --server "$tmp/wlserver" "${files[@]}"
awk '/^\/\/\/ Opcode of (request|event) / {
    split($5,a,"`"); split(a[2],b,/[.]/)
    key=b[1] "_" $4 "_" b[2]
    if (getline <= 0 || $1!="pub" || $2!="const" || $6 !~ /^[0-9]+u16$/) exit 1
    sub(/u16$/,"",$6); print key,$6
}' "$bwl"/proto/*.blood | sort >"$tmp/bwl"
test -s "$tmp/bwl"
for side in wlgen wlserver; do
    awk -f tests/protocol.awk "$tmp/$side"/protocol_*.blood |
        awk '$1=="message" {print $2,$3}' | sort >"$tmp/current"
    diff -u "$tmp/bwl" "$tmp/current"
    (cd "$tmp/$side" && blood check && blood lint)
done
echo "Matched $(wc -l <"$tmp/bwl") message names, directions and opcodes on both sides"
