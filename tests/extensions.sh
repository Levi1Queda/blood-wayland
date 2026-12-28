#!/usr/bin/env bash
set -euo pipefail
unset BLOOD_DB
root=$(cd -- "$(dirname "$0")/.." && pwd -P)
profile=${1:---dev}
case $profile in --dev|--release) ;; *) echo "usage: tests/extensions.sh [--dev|--release]" >&2; exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if [[ -z ${WL_SCAN:-} ]]; then
    export WL_SCAN="$tmp/wl-scan"
    cp -r "$root/scan" "$tmp/scan"
    cp "$root/workspace.blood" "$tmp/"
    (cd "$tmp/scan" && blood build scan.main "$profile" -o "$WL_SCAN")
fi
xml="$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/security-context/security-context-v1.xml"
"$root/assemble.sh" --server "$tmp/wlserver" "$xml"
cp -r "$root/extensions" "$tmp/wlext"
cp -r "$root/tests/extensions" "$tmp/extensions_test"
cd "$tmp"
echo 'Workspace { members: ["wlserver","wlext","extensions_test"] }' > workspace.blood
blood pkg lock
blood check
blood lint
blood build extensions_test.main "$profile" -o check
mkdir -m700 runtime
cd runtime
ulimit -Sn 64
env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$PWD" timeout -k 2 20 python3 ../extensions_test/peer.py
