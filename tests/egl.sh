#!/usr/bin/env bash
# Off by default. Test only the opt-in renderer and its SDK consumer.
set -euo pipefail
unset BLOOD_DB WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY BLOOD_CUBE_REQUIRE_EGL BLOOD_CUBE_SOFTWARE
profile=--dev
headless=0
dma=0
capture=
while (( $# )); do
    case $1 in
        --release|--dev) profile=$1 ;;
        --headless) headless=1 ;;
        --dmabuf) dma=1 ;;
        --capture) shift; capture=$(realpath -m -- "${1:?expected PNG path}"); headless=1 ;;
        *) echo 'usage: tests/egl.sh [--dev|--release] [--dmabuf] [--headless] [--capture FILE.png]' >&2; exit 2 ;;
    esac
    shift
done
cd "$(dirname "$0")/.."
pkg-config --print-errors --exists 'egl >= 1.5' glesv2
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
export XDG_RUNTIME_DIR="$tmp"
export LP_NUM_THREADS=${LP_NUM_THREADS:-2}
scripts/sdk.sh "$tmp/sdk" cube
cp -r tests/egl_snapshot "$tmp/sdk/egl_snapshot"
mv "$tmp/sdk/egl_snapshot/main_tests.blood" "$tmp/sdk/egl_snapshot/main.blood"
sed -i 's/members: \[/members: ["egl_snapshot",/' "$tmp/sdk/workspace.blood"
(
    cd "$tmp/sdk"
    blood pkg lock
    blood test "$profile" wlegl/renderer_tests.blood cube/software.blood egl_snapshot/main.blood
    blood check wlegl cube egl_snapshot
    blood lint wlegl cube egl_snapshot
    blood build cube.main "$profile" -o "$tmp/blood-cube"
    blood build egl_snapshot.main "$profile" -o "$tmp/blood-dmabuf"
)
bin="$tmp/blood-cube"
timeout 20 "$bin" --probe "$tmp/pixels.bgra"
test "$(wc -c < "$tmp/pixels.bgra")" -eq 1382400
LIBGL_ALWAYS_SOFTWARE=1 timeout 20 "$bin" --probe
if (( dma )); then timeout 20 "$tmp/blood-dmabuf"; fi
if (( headless )); then
    BLOOD_CUBE_REQUIRE_EGL=1 tests/headless.sh "$bin" "$capture"
    BLOOD_CUBE_SOFTWARE=1 tests/headless.sh "$bin"
    export WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
    unset DBUS_SESSION_BUS_ADDRESS
    BLOOD_CUBE_REQUIRE_EGL=1 timeout -k 2 20 cage -- "$bin" --animate-test > "$tmp/frames"
    grep -Fx 'four frame callbacks received' "$tmp/frames"
fi
