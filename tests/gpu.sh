#!/usr/bin/env bash
# Requires a GPU driver supporting EGL_ANDROID_native_fence_sync.
set -euo pipefail
cd "$(dirname "$0")/.."
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY WAYLAND_DEBUG
profile=${1:---dev}
case $profile in --dev|--release) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
base=$(pkg-config --variable=pkgdatadir wayland-protocols)
xml=("$base/stable/linux-dmabuf/linux-dmabuf-v1.xml" "$base/unstable/linux-explicit-synchronization/linux-explicit-synchronization-unstable-v1.xml")
./assemble.sh "$tmp/wlgen" "${xml[@]}"
./assemble.sh --server "$tmp/wlserver" "${xml[@]}"
cp -r render/egl "$tmp/wlegl"
cp -r render/dmabuf "$tmp/wldmabuf"
cp -r tests/gpu "$tmp/gpu"
mv "$tmp/gpu/main_tests.blood" "$tmp/gpu/main.blood"
cd "$tmp"
echo 'Workspace { members: ["wlgen","wlserver","wlegl","wldmabuf","gpu"] }' >workspace.blood
blood pkg lock
blood check
blood lint
blood test "$profile" wldmabuf gpu/main.blood
blood build gpu.main "$profile" -o ./check
mkdir -m700 runtime
XDG_RUNTIME_DIR="$tmp/runtime" timeout 15 ./check
test -z "$(ls -A runtime)"
