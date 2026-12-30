#!/usr/bin/env bash
# Requires a GPU driver supporting EGL_ANDROID_native_fence_sync.
set -euo pipefail
cd "$(dirname "$0")/.."
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY WAYLAND_DEBUG
profile=${1:---dev}
case $profile in --dev|--release) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tests/gpu-workspace.sh "$tmp/sdk"
cd "$tmp/sdk"
blood test "$profile" wldmabuf gpu/main.blood
blood build gpu.main "$profile" -o ./check
mkdir -m700 "$tmp/runtime"
XDG_RUNTIME_DIR="$tmp/runtime" timeout 15 ./check --fences | tee "$tmp/result"
grep -q "^DMA-BUF through libwayland:" "$tmp/result"
test -z "$(ls -A "$tmp/runtime")"
