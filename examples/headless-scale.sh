#!/usr/bin/env bash
# Native client plus a software compositor. Only their private socket is visible.
set -euo pipefail
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
cd "$(dirname "$0")/.."
profile=${1:---dev}
case $profile in --release|--dev) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
SDK_NATIVE_WINDOW=only scripts/sdk.sh "$tmp/sdk" scale_client scale_host
(
    cd "$tmp/sdk"
    blood check
    blood lint
    blood build scale_client.main "$profile" -o "$tmp/client"
    blood build scale_host.main "$profile" -o "$tmp/server"
)
libs=$(ldd "$tmp/client")
if [[ $libs == *libwayland* ]]; then echo "$libs" >&2; exit 1; fi
check_frames() {
    timeout -k 2 20 tests/blood-pair.sh "$tmp/server" "$1" | tee "$tmp/frames"
    grep -qx 'five frames verified before and after composition' "$tmp/frames"
    grep '^buffer ' "$tmp/frames" | cut -d' ' -f2 | paste -sd, - >"$tmp/sizes"
}
check_frames "$tmp/client"
grep -qx '401x226,401x226,482x272,482x272,640x360' "$tmp/sizes"
if [[ -n ${BWL_SCALE_CLIENT:-} ]]; then
    echo 'bwl WaylandWindow on the same compositor'
    check_frames "$BWL_SCALE_CLIENT"
    grep -qx '321x181,321x181,321x181,321x181,640x360' "$tmp/sizes"
fi
