#!/usr/bin/env bash
# Private Wayland socket, real Linux DMA-BUF descriptors and DRM syncobj FDs.
set -euo pipefail
cd "$(dirname "$0")/.."
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY WAYLAND_DEBUG
profile=${1:---dev}
case $profile in --dev|--release|--check) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tests/gpu-workspace.sh "$tmp/sdk"
cd "$tmp/sdk"
if [[ $profile == --check ]]; then
    blood test wlsync wlegl/nv12.blood wldmabuf
    exit 0
fi
blood test "$profile" wlsync wlegl/nv12.blood wldmabuf
blood build gpu.main "$profile" -o "$tmp/planes"
for dev in /dev/dri/renderD128 /dev/udmabuf; do
    if [[ ! -c $dev || ! -r $dev || ! -w $dev ]]; then
        echo "No access to $dev. Use tests/planes.sh --check for offline checks." >&2
        exit 1
    fi
done
mkdir -m700 "$tmp/runtime"
XDG_RUNTIME_DIR="$tmp/runtime" timeout -k 2 15 "$tmp/planes" --planes | tee "$tmp/result"
grep -qx "NV12 two planes and 8192 pixels verified" "$tmp/result"
grep -qx "Wayland DRM syncobj acquire and release verified above 2^32" "$tmp/result"
test -z "$(ls -A "$tmp/runtime")"
