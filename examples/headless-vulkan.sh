#!/usr/bin/env bash
# CPU Vulkan only. Keep the loader, client and compositor on a private socket.
set -euo pipefail
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
cd "$(dirname "$0")/.."
export VK_DRIVER_FILES=${LVP_ICD:-/usr/share/vulkan/icd.d/lvp_icd.x86_64.json}
[[ -r $VK_DRIVER_FILES ]] || { echo 'Set LVP_ICD to the Mesa lavapipe ICD JSON' >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cc -std=c11 -Wall -Wextra -Werror -fPIC -shared tests/wsi-probe.c -o "$tmp/libwsi_probe.so" $(pkg-config --cflags --libs vulkan)
scripts/sdk.sh "$tmp/sdk" vulkan scale_host
(
    cd "$tmp/sdk"
    export LIBRARY_PATH="$tmp${LIBRARY_PATH:+:$LIBRARY_PATH}"
    blood check
    blood lint
    blood build vulkan.main --dev -o "$tmp/client"
    blood build scale_host.main --dev -o "$tmp/host"
)
timeout -k 2 25 tests/blood-pair.sh "$tmp/host" env LD_LIBRARY_PATH="$tmp" "$tmp/client" | tee "$tmp/result"
grep -qx 'five frames verified before and after composition' "$tmp/result"
grep '^buffer ' "$tmp/result" | cut -d' ' -f2 | paste -sd, - | grep -qx '401x226,401x226,482x272,482x272,640x360'
