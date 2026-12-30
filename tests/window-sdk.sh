#!/usr/bin/env bash
# Deterministic extension traffic on a private socket. No GUI or GPU.
set -euo pipefail
unset BLOOD_DB WAYLAND_SOCKET WAYLAND_DEBUG WAYLAND_DISPLAY DISPLAY
cd "$(dirname "$0")/.."
profile=${1:---dev}
case $profile in --dev|--release) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
base=$(pkg-config --variable=pkgdatadir wayland-protocols)
export SDK_EXAMPLE_DIR=$PWD/tests
export SDK_EXTRA_XML
SDK_EXTRA_XML=$(while IFS= read -r item; do printf '%s/%s\n' "$base" "$item"; done <protocols/client.list)
scripts/sdk.sh "$tmp/sdk" window_sdk
(
    cd "$tmp/sdk"
    blood check
    blood lint
    blood build window_sdk.main "$profile" -o "$tmp/check"
)
timeout -k 2 16 tests/blood-pair.sh "$tmp/check" "$tmp/check" --client
timeout -k 2 16 tests/blood-pair.sh "$tmp/check" "$tmp/check" --buffer-client
