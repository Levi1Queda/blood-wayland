#!/usr/bin/env bash
set -euo pipefail
unset WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DISPLAY DBUS_SESSION_BUS_ADDRESS
runtime=$(mktemp -d)
cleanup() {
    for pid in "${window:-}" "${desktop:-}"; do
        if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" || true; fi
    done
    rm -rf -- "$runtime"
}
trap cleanup EXIT
export XDG_RUNTIME_DIR="$runtime"
coproc DESK { exec ./desktop --headless --until-idle --capture "$runtime/first.bgra"; }
desktop=$DESK_PID
exec 4<&"${DESK[0]}"
read -rt 5 WAYLAND_DISPLAY <&4
export WAYLAND_DISPLAY
test -S "$runtime/$WAYLAND_DISPLAY"
coproc CLIENT { exec ./window --capture; }
window=$CLIENT_PID
exec 5<&"${CLIENT[0]}" 6>&"${CLIENT[1]}"
read -rt 5 frame <&5
echo "$frame"
read -rt 5 capture <&4
[[ $capture == "captured 1280x720 BGRA (1 surfaces)" ]]
./observer
echo yes >&6
wait "$window"
window=''
wait "$desktop"
desktop=''
