#!/usr/bin/env bash
# Run the server and one client command on a private Wayland socket.
set -euo pipefail
runtime=$(mktemp -d)
cleanup() {
    if [[ -n ${HOST_PID:-} ]]; then
        kill "$HOST_PID" 2>/dev/null || true
        wait "$HOST_PID" 2>/dev/null || true
    fi
    rm -rf -- "$runtime"
}
trap cleanup EXIT
unset DISPLAY WAYLAND_SOCKET WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS
export XDG_RUNTIME_DIR=$runtime
coproc HOST { exec "$1"; }
pid=$HOST_PID
exec 4<&"${HOST[0]}"
read -r -t 5 socket <&4
[[ "$socket" == wayland-* && -S "$runtime/$socket" ]]
shift
WAYLAND_DISPLAY="$socket" "$@" 4<&-
cat <&4
wait "$pid"
test -z "$(ls -A "$runtime")"
