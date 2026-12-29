#!/usr/bin/env bash
set -euo pipefail
unset BLOOD_DB
root=$(cd -- "$(dirname "$0")/.." && pwd -P)
profile=${1:---dev}
case $profile in --dev|--release) ;; *) echo "usage: tests/compositor.sh [--dev|--release]" >&2; exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if [[ -z ${WL_SCAN:-} ]]; then
    export WL_SCAN="$tmp/wl-scan"
    (cd "$root/scan" && blood build scan.main "$profile" -o "$WL_SCAN")
fi
base=$(pkg-config --variable=pkgdatadir wayland-protocols)
protocols=()
while IFS= read -r path; do protocols+=("$base/$path"); done <"$root/protocols/server.list"
protocols+=("$root"/protocols/wlr-*.xml)
"$root/assemble.sh" --server "$tmp/wlserver" "${protocols[@]}"
"$root/assemble.sh" "$tmp/wlgen" "${protocols[@]}"
cp -r "$root/compositor" "$tmp/wlcompositor"
cp -r "$root/tests/compositor" "$tmp/compositor_test"
echo 'Workspace { members: ["wlserver","wlgen","wlcompositor","compositor_test"] }' > "$tmp/workspace.blood"
(
    cd "$tmp"
    blood pkg lock
    blood test wlcompositor "$profile"
    blood check
    blood lint
    blood build compositor_test.main "$profile" -o ./check
    mkdir -m700 runtime
    ulimit -Sn 64
    env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$tmp/runtime" timeout -k 2 15 ./check
    test -z "$(ls -A runtime)"
)
if [[ ${WL_CLIPBOARD_TEST:-0} == 1 ]]; then timeout -k 2 25 "$root/tests/control.sh" "$tmp/check"; fi
if [[ -n ${DESKTOP:-} ]]; then
    window=${SUNSET:-}
    if [[ -z $window ]]; then
        cp -r "$root/examples/window" "$tmp/window"
        echo 'Workspace { members: ["wlgen","window"] }' > "$tmp/workspace.blood"
        window="$tmp/sunset"
        (cd "$tmp" && blood pkg lock && blood build window.main "$profile" -o "$window")
    fi
    timeout -k 2 35 "$root/tests/compositor-desktop.sh" "$DESKTOP" "$window" "${WPET:-}"
fi
