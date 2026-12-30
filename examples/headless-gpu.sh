#!/usr/bin/env bash
# Opt-in hardware test. Only the private headless output is captured.
set -euo pipefail
cd "$(dirname "$0")/.."
unset BLOOD_DB DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS
export WLR_BACKENDS=headless WLR_RENDERER=gles2 WLR_HEADLESS_OUTPUTS=1
export WLR_RENDER_DRM_DEVICE=${WLR_RENDER_DRM_DEVICE:-/dev/dri/renderD128}
if [[ ! -c $WLR_RENDER_DRM_DEVICE || ! -r $WLR_RENDER_DRM_DEVICE || ! -w $WLR_RENDER_DRM_DEVICE ]]; then
    echo "No accessible GPU render node at $WLR_RENDER_DRM_DEVICE" >&2
    exit 1
fi
for tool in cage grim python3; do command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 1; }; done
pkg-config --print-errors --exists 'egl >= 1.5' glesv2 vulkan
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export XDG_RUNTIME_DIR="$tmp"
cc -std=c11 -Wall -Wextra -Werror -fPIC -shared tests/wsi-probe.c -o "$tmp/libwsi_probe.so" $(pkg-config --cflags --libs vulkan)
scripts/sdk.sh --client-only "$tmp/sdk" gpu_window vulkan
(
    cd "$tmp/sdk"
    export LIBRARY_PATH="$tmp${LIBRARY_PATH:+:$LIBRARY_PATH}"
    blood check
    blood lint
    blood build gpu_window.main --dev -o "$tmp/gles"
    blood build vulkan.main --dev -o "$tmp/vulkan"
)
for client in vulkan gles; do
    if ! timeout -k 2 20 cage -- python3 -I tests/gpu_capture.py "$tmp" "$client" >"$tmp/result" 2>"$tmp/cage.log" ||
        ! grep -qx "$client verified" "$tmp/result"; then
        cat "$tmp/result" >&2
        if [[ -f $tmp/client.log ]]; then
            grep -v '^\[' "$tmp/client.log" | tail -12 >&2 || true
        fi
        grep -v 'extensions:' "$tmp/cage.log" | tail -20 >&2 || true
        exit 1
    fi
    cat "$tmp/result"
done
