#!/usr/bin/env bash
set -euo pipefail
case ${1:-} in
    ''|--once|--headless|--blood) ;;
    *) echo 'usage: examples/window.sh [--once | --blood | --headless [capture.png]]' >&2; exit 2 ;;
esac
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if ! protocols=$(pkg-config --variable=pkgdatadir wayland-protocols) || [[ -z $protocols ]]; then
    echo 'Could not find wayland-protocols with pkg-config.' >&2
    exit 1
fi
xdg="$protocols/stable/xdg-shell/xdg-shell.xml"
if [[ ! -r $xdg ]]; then echo "Missing xdg-shell protocol XML: $xdg" >&2; exit 1; fi
if [[ -z ${WL_SCAN:-} ]]; then
    export WL_SCAN="$tmp/wl-scan"
    (cd "$root/scan" && env -u BLOOD_DB blood build scan.main --release -o "$WL_SCAN")
fi
"$root/assemble.sh" "$tmp/wlgen" "$xdg"
cp -r "$root/examples/window" "$tmp/window"
if [[ ${1:-} == --blood ]]; then
    "$root/assemble.sh" --server "$tmp/wlserver" "$xdg"
    cp -r "$root/examples/headless-server" "$tmp/headless"
    echo 'Workspace { members: ["wlgen", "wlserver", "headless", "window"] }' > "$tmp/workspace.blood"
else
    echo 'Workspace { members: ["wlgen", "window"] }' > "$tmp/workspace.blood"
fi
(
    cd "$tmp"
    unset BLOOD_DB
    blood pkg lock
    blood build window.main -o "$tmp/sunset"
    if [[ ${1:-} == --blood ]]; then blood build headless.main -o "$tmp/server"; fi
)
if [[ ${1:-} == --blood ]]; then
    timeout -k 2 15 "$root/tests/blood-pair.sh" "$tmp/server" "$tmp/sunset"
elif [[ ${1:-} == --headless ]]; then
    "$root/tests/headless.sh" "$tmp/sunset" "${2:-}"
else
    "$tmp/sunset" "$@"
fi
