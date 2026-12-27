#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY
runtime=$(mktemp -d)
trap 'rm -rf -- "$runtime"' EXIT
export XDG_RUNTIME_DIR="$runtime"
blood pkg lock
blood run app.main
