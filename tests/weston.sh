#!/usr/bin/env bash
set -euo pipefail
if [[ ${1:-} == --run && $# -ge 2 ]]; then
    shift
    raw=1
    height=${BWL_WESTON_HEIGHT:-360}
elif [[ $# == 1 || $# == 3 ]]; then
    raw=0
    height=360
    bin=$(realpath "$1")
else
    echo 'usage: tests/weston.sh CLIENT [REFERENCE_SO BLOOD_SO] | --run CLIENT [ARGS...]' >&2
    exit 2
fi
run_client() {
    if [[ $# == 1 ]]; then
        timeout -k 2 12 "$bin" --once >"$runtime/client.log" &&
            grep -qx 'frame 640x360 XRGB8888' "$runtime/client.log" &&
            grep -qx 'buffers released, window closed' "$runtime/client.log"
    else
        timeout -k 2 12 "$bin" "$2" >"$runtime/reference.log" &&
            timeout -k 2 12 env LD_LIBRARY_PATH="$(dirname "$3")" "$bin" "$3" >"$runtime/client.log" &&
            diff -u "$runtime/reference.log" "$runtime/client.log"
    fi
}
runtime=$(mktemp -d)
pid=
cleanup() {
    if [[ -n $pid ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
    rm -rf -- "$runtime"
}
trap cleanup EXIT
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$runtime
socket=wayland-weston
if (( !raw )); then weston --version; fi
weston --no-config --backend=headless --renderer=pixman --shell=kiosk-shell.so \
    --width=640 --height="$height" --idle-time=0 --socket="$socket" >"$runtime/weston.log" 2>&1 &
pid=$!
for ((attempt=0; attempt<100; attempt++)); do
    [[ -S $runtime/$socket ]] && break
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.05
done
if [[ ! -S $runtime/$socket ]]; then
    cat -- "$runtime/weston.log" >&2
    exit 125
fi
if (( raw )); then
    # Preserve partial stdout and the client's exit status for diagnostic tests.
    status=0
    WAYLAND_DISPLAY="$socket" timeout -k 2 8 "$@" || status=$?
    if ! kill -0 "$pid" 2>/dev/null; then
        cat -- "$runtime/weston.log" >&2
        wait "$pid" || exit $?
        exit 125
    fi
    exit "$status"
fi
if ! WAYLAND_DISPLAY="$socket" run_client "$@"; then
    cat -- "$runtime/weston.log" >&2
    if [[ -f $runtime/client.log ]]; then cat -- "$runtime/client.log" >&2; fi
    exit 1
fi
cat -- "$runtime/client.log"
