#!/usr/bin/env bash
# Optional sanitizer pass for ownership across the native callback boundary.
set -euo pipefail
unset BLOOD_DB WAYLAND_SOCKET WAYLAND_DISPLAY WAYLAND_DEBUG DISPLAY
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if [[ -z ${WL_SCAN:-} ]]; then
    export WL_SCAN="$tmp/scan"
    (cd scan && blood build scan.main --release -o "$WL_SCAN")
fi
base=$(pkg-config --variable=pkgdatadir wayland-protocols)
export SDK_EXTRA_XML
SDK_EXTRA_XML=$(printf '%s\n' "$PWD/tests/echo.xml" "$base/stable/linux-dmabuf/linux-dmabuf-v1.xml" \
    "$base/stable/viewporter/viewporter.xml" "$base/staging/fractional-scale/fractional-scale-v1.xml")
scripts/sdk.sh "$tmp/sdk" desktop clipboard
cp -r tests/multi "$tmp/sdk/multi"
cp examples/poll/step.blood "$tmp/sdk/multi/"
cat >"$tmp/sdk/multi/package.blood" <<'BLOOD'
Package {
    name: "multi"
    entry: "multi.main"
    ffi: Ffi { symbols: ["poll","raise","fcntl"] }
    deps: [Dep { name: "wlgen", allow_ffi: true }, Dep { name: "wlserver", allow_ffi: true }]
}
BLOOD
(
    cd "$tmp/sdk"
    sed -i 's/members: \[/members: ["multi",/' workspace.blood
    blood pkg lock
    for name in multi desktop clipboard; do
        blood build "$name.main" --dev --asan -o "$tmp/$name"
    done
)
mkdir -m700 "$tmp/private"
export ASAN_OPTIONS=detect_leaks=1:halt_on_error=1
(ulimit -Sn 64; XDG_RUNTIME_DIR="$tmp/private" timeout 60 "$tmp/multi")
test -z "$(ls -A "$tmp/private")"
timeout 35 tests/clipboard.sh "$tmp/desktop" "$tmp/clipboard"
