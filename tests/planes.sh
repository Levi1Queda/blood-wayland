#!/usr/bin/env bash
# Private Wayland socket, real Linux DMA-BUF descriptors and DRM syncobj FDs.
set -euo pipefail
cd "$(dirname "$0")/.."
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY WAYLAND_DEBUG
profile=${1:---dev}
case $profile in --dev|--release|--check) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
SDK_GPU=1 SDK_EXAMPLE_DIR="$PWD/tests" scripts/sdk.sh "$tmp/sdk" planes
cd "$tmp/sdk"
blood check
blood lint
if [[ $profile == --check ]]; then
    blood test wlsync wlegl/nv12.blood wldmabuf
    exit 0
fi
blood test "$profile" wlsync wlegl/nv12.blood wldmabuf
blood build planes.main "$profile" -o "$tmp/planes"
for dev in /dev/dri/renderD128 /dev/udmabuf; do
    if [[ ! -c $dev || ! -r $dev || ! -w $dev ]]; then
        echo "No access to $dev. Use tests/planes.sh --check for offline checks." >&2
        exit 1
    fi
done
mkdir -m700 "$tmp/runtime"
XDG_RUNTIME_DIR="$tmp/runtime" timeout -k 2 15 "$tmp/planes"
test -z "$(ls -A "$tmp/runtime")"
