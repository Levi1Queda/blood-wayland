#!/usr/bin/env bash
# Never expose the user's real clipboard to this test.
set -euo pipefail
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS WAYLAND_DEBUG
runtime=$(mktemp -d)
cleanup() {
    for pid in "${source_pid:-}" "${desktop_pid:-}"; do
        if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
    done
    rm -rf -- "$runtime"
}
trap cleanup EXIT
export XDG_RUNTIME_DIR=$runtime
for selection in clipboard primary; do
    args=()
    if [[ $selection == primary ]]; then args+=(--primary); fi
    unset WAYLAND_DISPLAY
    coproc CONTROL { exec "$1" --control; }
    desktop_pid=$CONTROL_PID
    exec 4<&"${CONTROL[0]}"
    read -r -t 5 WAYLAND_DISPLAY <&4
    export WAYLAND_DISPLAY
    [[ $WAYLAND_DISPLAY == wayland-* && -S "$runtime/$WAYLAND_DISPLAY" ]]
    text="blood-wayland • $selection"
    wl-copy "${args[@]}" --foreground --paste-once --type text/plain "$text" &
    source_pid=$!
    read -r -t 5 line <&4
    [[ $line == offered ]]
    result=$(timeout 5 wl-paste "${args[@]}" --no-newline --type text/plain)
    [[ $result == "$text" ]]
    wait "$source_pid"; source_pid=''
    wait "$desktop_pid"; desktop_pid=''
    exec 4<&-
    echo "wl-clipboard: $selection transferred on a private display"
done
