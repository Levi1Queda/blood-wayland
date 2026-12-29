#!/usr/bin/env bash
# Boot two real Blood Desktop processes, nested on private Wayland sockets.
set -euo pipefail
desktop=$(realpath "$1")
window=$(realpath "$2")
wpet=${3:-}
tmp=$(mktemp -d)
cleanup() {
    for pid in "${second:-}" "${first:-}" "${inner:-}" "${outer:-}"; do
        if [[ -n $pid ]]; then
            kill "$pid" 2>/dev/null || true
            wait "$pid" 2>/dev/null || true
        fi
    done
    rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'echo "Nested desktop failed at line $LINENO: $BASH_COMMAND" >&2' ERR
unset WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY DBUS_SESSION_BUS_ADDRESS
mkdir -m700 "$tmp/runtime"
export XDG_RUNTIME_DIR="$tmp/runtime"
coproc OUTER { exec "$desktop" --headless --until-idle --width 1200 --height 720; }
outer=$OUTER_PID
exec 4<&"${OUTER[0]}"
read -r -t 5 host <&4
test -S "$XDG_RUNTIME_DIR/$host"
after=2
if [[ -n $wpet ]]; then after=3; fi
coproc INNER { export WAYLAND_DISPLAY="$host"; exec "$desktop" --nested --socket blood-inner --until-idle --capture "$tmp/frame" --after "$after"; }
inner=$INNER_PID
exec 5<&"${INNER[0]}"
read -r -t 5 socket <&5
test -S "$XDG_RUNTIME_DIR/$socket"
[[ $host != "$socket" ]]
export WAYLAND_DISPLAY="$socket"
# Keep the first two windows mapped until the overlay callback arrives.
coproc FIRST { exec "$window" --capture; }
first=$FIRST_PID
exec 6<&"${FIRST[0]}" 7>&"${FIRST[1]}"
read -r -t 8 line <&6
echo "First window: $line"
[[ $line == 'frame 432x320 XRGB8888' ]]
coproc SECOND { exec "$window" --capture; }
second=$SECOND_PID
exec 8<&"${SECOND[0]}" 9>&"${SECOND[1]}"
read -r -t 8 line <&8
echo "Second window: $line"
[[ $line == 'frame 432x320 XRGB8888' ]]
if [[ -n $wpet ]]; then
    timeout -k 1 8 "$wpet" --once | grep -Fx 'Wpet layer-shell frame 144 x 120'
fi
read -r -t 8 capture <&5
echo "$capture"
[[ $capture == "captured 720x480 BGRA ($after surfaces)" ]]
[[ $(wc -c < "$tmp/frame") == 1382400 ]]
echo yes >&7
echo yes >&9
read -r -t 8 line <&6
[[ $line == 'buffers released, window closed' ]]
read -r -t 8 line <&8
[[ $line == 'buffers released, window closed' ]]
wait "$first"; first=''
wait "$second"; second=''
wait "$inner"; inner=''
wait "$outer"; outer=''
test -z "$(ls -A "$XDG_RUNTIME_DIR")"
echo "Blood Desktop: nested over headless, two XDG clients released and both sockets cleaned"
