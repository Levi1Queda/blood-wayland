#!/usr/bin/env bash
# Two independent high-level clients transfer more than the pipe capacity.
set -euo pipefail
unset WAYLAND_SOCKET DISPLAY WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS WAYLAND_DEBUG
runtime=$(mktemp -d)
cleanup() {
    for pid in "${source_pid:-}" "${desktop_pid:-}"; do
        if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
    done
    rm -rf -- "$runtime"
}
trap cleanup EXIT
export XDG_RUNTIME_DIR=$runtime
coproc DESK { exec "$1" --headless --until-idle; }
desktop_pid=$DESK_PID
exec 4<&"${DESK[0]}"
read -r -t 5 WAYLAND_DISPLAY <&4
export WAYLAND_DISPLAY
test -S "$runtime/$WAYLAND_DISPLAY"
coproc OFFER { exec "$2" --source; }
source_pid=$OFFER_PID
exec 5<&"${OFFER[0]}" 6>&"${OFFER[1]}"
read -r -t 8 line <&5
[[ $line == 'selection ready' ]]
timeout 12 "$2" --sink | grep -E '^verified [1-9][0-9]{5} UTF-8 bytes$'
echo done >&6
wait "$source_pid"; source_pid=''
wait "$desktop_pid"; desktop_pid=''
test -z "$(ls -A "$runtime")"
