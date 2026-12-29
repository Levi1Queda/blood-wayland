#!/usr/bin/env bash
# Usage: ./run.sh /path/to/blood-wayland
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DISPLAY DBUS_SESSION_BUS_ADDRESS BLOOD_DB WL_SCAN SDK_NATIVE_WINDOW
git -C "${1:?provide SDK checkout}" archive 58f70df11fe02fce5a263ac95ea381e4d5539374 | tar -x -C "$tmp"
export SDK_EXTRA_XML="$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/ext-foreign-toplevel-list/ext-foreign-toplevel-list-v1.xml"
"$tmp/scripts/sdk.sh" "$tmp/build" desktop window
mkdir "$tmp/bin"
cd "$tmp/build"
cp -r "$here/observer" .
sed -i 's/"window"\]/"window","observer"]/' workspace.blood
blood pkg lock
blood check
blood lint
blood build desktop.main --dev -o ../bin/desktop
blood build window.main --dev -o ../bin/window
blood build observer.main --dev -o ../bin/observer
cd ../bin
timeout -k 2 15 bash "$here/test.sh"
