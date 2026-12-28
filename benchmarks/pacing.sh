#!/usr/bin/env bash
set -euo pipefail
unset WAYLAND_DEBUG WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY DBUS_SESSION_BUS_ADDRESS BLOOD_DB BLOOD_RT_SCRUB
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -m700 "$tmp/run"
SDK_EXAMPLE_DIR=$PWD/benchmarks scripts/sdk.sh "$tmp/sdk" latency >&2
(
    cd "$tmp/sdk"
    blood check latency
    blood lint latency
    blood build latency.main --release -o "$tmp/latency"
) >&2
export XDG_RUNTIME_DIR="$tmp/run"
export WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
timeout -k 2 32 cage -- "$tmp/latency" >"$tmp/data"
test "$(wc -l < "$tmp/data")" -eq 257
cat "$tmp/data"
