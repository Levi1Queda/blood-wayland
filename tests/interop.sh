#!/usr/bin/env bash
# The two implementations run in separate processes over private sockets.
set -euo pipefail
if [[ $# != 1 ]]; then echo 'usage: tests/interop.sh PATH_TO_BWL_CHECKOUT | --fetch' >&2; exit 2; fi
if [[ $1 == --fetch ]]; then peer=; else peer=$(realpath "$1"); fi
revision=61fefe76a2be861da8c8dadbf5ef705277ae30a8
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
if [[ -z $peer ]]; then
    peer="$tmp/upstream"
    git init -q --object-format=sha1 "$peer"
    git -C "$peer" fetch -q --no-tags --depth=1 https://github.com/ribelo/bwl.git "$revision"
fi
mkdir "$tmp/bwl"
# Use the upstream transport and runtime verbatim. Omit its XML tool and
# test suite, which have additional package dependencies.
git -C "$peer" archive "$revision" LICENSE package.blood c proto \
    client.blood client_types.blood compositor.blood compositor_types.blood \
    dmabuf.blood object_map.blood scm.blood seat.blood server.blood \
    shm.blood surface.blood transport.blood wire.blood | tar -x -C "$tmp/bwl"
(
    cd "$tmp/bwl"
    sed -i '/^    deps: \[/,/^    \]/d; /^    test_deps: \[/,/^    \]/d' package.blood
    for role in compositor client; do
        cp "$root/tests/interop/$role.blood" main.blood
        blood build bwl.main --release -o "$tmp/bwl-$role"
    done
)
(cd scan && blood build scan.main --release -o "$tmp/wl-scan")
export WL_SCAN="$tmp/wl-scan"
xdg="$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"
./assemble.sh "$tmp/wlgen" "$xdg"
./assemble.sh --server "$tmp/wlserver" "$xdg"
cp -r examples/window "$tmp/window"
cp -r examples/headless-server "$tmp/headless"
(
    cd "$tmp"
    echo 'Workspace { members: ["wlgen","wlserver","window","headless"] }' > workspace.blood
    blood pkg lock
    blood build window.main --release -o ./client
    blood build headless.main --release -o ./server
)
timeout -k 2 15 tests/blood-pair.sh "$tmp/bwl-compositor" "$tmp/client" | tee "$tmp/frames"
grep -qx 'frame 321x181 XRGB8888' "$tmp/frames"
grep -qx 'bwl captured 321x181' "$tmp/frames"
timeout -k 2 15 tests/blood-pair.sh "$tmp/server" "$tmp/bwl-client" | tee "$tmp/reverse"
grep -qx 'bwl: frame and close verified' "$tmp/reverse"
grep -qx 'Blood compositor: 640x360, SHM pixels and close verified' "$tmp/reverse"
