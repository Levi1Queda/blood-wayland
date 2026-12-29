#!/usr/bin/env bash
# Optional experimental endpoint. Keep libwayland in the independent C
# processes only. No compositor, network, or inherited display is needed.
set -euo pipefail
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET
profile=${1:---dev}
if (( $# > 1 )) || [[ $profile != --dev && $profile != --release ]]; then
    echo 'usage: tests/native.sh [--dev|--release]' >&2
    exit 2
fi
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
export XDG_RUNTIME_DIR="$tmp"
xdg="$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"
./assemble.sh --native "$tmp/wlnative" tests/echo.xml tests/native/types.xml "$xdg"
mkdir "$tmp/wiretest"
cp tests/native/*.blood "$tmp/wiretest/"
sed -e 's/^namespace window$/namespace wiretest/' -e '/^test /,$d' examples/window/draw.blood > "$tmp/wiretest/draw.blood"
echo 'Workspace { members: ["wlnative","wiretest"] }' > "$tmp/workspace.blood"
(
    cd "$tmp"
    blood test "$profile"
    blood check
    blood lint
    blood build wiretest.main "$profile" -o "$tmp/peer"
)
libs=$(ldd "$tmp/peer")
if [[ $libs == *libwayland* ]]; then echo "$libs" >&2; exit 1; fi
timeout 15 "$tmp/peer" --pair "$tmp/socket"
echo 'wlnative: private pair, wire types, IDs, 28 fds under pressure, no libwayland linkage'
wayland-scanner -s server-header < tests/echo.xml > "$tmp/echo-server.h"
wayland-scanner -s client-header < tests/echo.xml > "$tmp/echo-client.h"
wayland-scanner -s private-code < tests/echo.xml > "$tmp/echo.c"
wayland-scanner -s server-header < "$xdg" > "$tmp/xdg-server.h"
wayland-scanner -s private-code < "$xdg" > "$tmp/xdg.c"
for role in client server; do
    cc -std=c11 -Wall -Wextra -Werror -I"$tmp" "tests/echo-$role.c" "$tmp/echo.c" \
        -o "$tmp/echo-$role" $(pkg-config --cflags --libs "wayland-$role")
done
cc -std=c11 -Wall -Wextra -Werror -I"$tmp" tests/window-server.c "$tmp/xdg.c" \
    -o "$tmp/window-server" $(pkg-config --cflags --libs wayland-server)
timeout 15 "$tmp/echo-server" "$tmp/peer" 1 2
timeout 15 "$tmp/echo-server" "$tmp/peer" 2 1
timeout 15 "$tmp/echo-server" "$tmp/peer" 2 2
timeout 15 "$tmp/echo-server" "$tmp/peer" 2 0
timeout 15 "$tmp/echo-server" "$tmp/peer" 0 1
timeout 15 "$tmp/echo-client" "$tmp/peer"
timeout 15 "$tmp/window-server" "$tmp/peer"

# Exercise both combinations with the SDK's default backend.
if [[ -n ${SDK_SERVER:-} ]]; then
    timeout -k 2 15 tests/blood-pair.sh "$SDK_SERVER" "$tmp/peer" --once
fi
if [[ -n ${SDK_CLIENT:-} ]]; then
    cat >"$tmp/serve" <<'SH'
#!/usr/bin/env bash
set -e
"$(dirname "$0")/peer" --serve-sdk
unlink "$XDG_RUNTIME_DIR/wayland-wire"
SH
    chmod +x "$tmp/serve"
    timeout -k 2 16 tests/blood-pair.sh "$tmp/serve" "$SDK_CLIENT" 32
    echo 'wlnative server: 9216 checked replies to wlgen'
fi
if [[ ${NATIVE_CAGE:-0} == 1 ]]; then tests/headless.sh "$tmp/peer"; fi
if [[ ${NATIVE_WESTON:-0} == 1 ]]; then tests/weston.sh "$tmp/peer"; fi

# Build the opt-in wlwindow API and reuse the independent resize peer.
SDK_NATIVE_WINDOW=only SDK_EXAMPLE_DIR="$PWD/tests" scripts/sdk.sh --client-only "$tmp/app" native_window
sed -e 's/^namespace window$/namespace native_window/' -e '/^test /,$d' examples/window/draw.blood > "$tmp/app/native_window/draw.blood"
(cd "$tmp/app" && blood check && blood lint && blood build native_window.main "$profile" -o "$tmp/app-peer")
libs=$(ldd "$tmp/app-peer")
if [[ $libs == *libwayland* ]]; then echo "$libs" >&2; exit 1; fi
timeout 15 "$tmp/window-server" "$tmp/app-peer"
timeout 15 "$tmp/window-server" "$tmp/app-peer" --cancel-frame
if [[ ${NATIVE_CAGE:-0} == 1 ]]; then tests/headless.sh "$tmp/app-peer"; fi
if [[ ${NATIVE_WESTON:-0} == 1 ]]; then tests/weston.sh "$tmp/app-peer"; fi
