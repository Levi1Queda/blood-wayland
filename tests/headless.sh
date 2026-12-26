#!/usr/bin/env bash
# Only the isolated compositor's socket is visible to the capture process.
set -euo pipefail
bin=$(realpath "$1")
out=${2:-}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if [[ -n $out ]]; then
    command -v grim >/dev/null
    if [[ -e $out || -L $out ]]; then echo "file already exists: $out" >&2; exit 1; fi
fi
export XDG_RUNTIME_DIR="$tmp"
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS
export WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
if ! timeout -k 2 15 cage -- bash -eu -c '
    : "${WAYLAND_DISPLAY:?}"
    if [[ -z $2 ]]; then exec "$1" --once; fi
    coproc DRAW { "$1" --capture; }
    pid=$DRAW_PID
    exec 4<&${DRAW[0]} 5>&${DRAW[1]}
    read -r -t 9 line <&4
    echo "$line"
    grim "$XDG_RUNTIME_DIR/frame.png"
    echo done >&5
    cat <&4
    wait "$pid"
' runner "$bin" "$out" >"$tmp/result" 2>"$tmp/log" ||
   ! grep -Eq '^frame [1-9][0-9]*x[1-9][0-9]* XRGB8888$' "$tmp/result" ||
   ! grep -qx 'buffers released, window closed' "$tmp/result"; then
    cat "$tmp/log" "$tmp/result" >&2
    exit 1
fi
cat "$tmp/result"
if [[ -n $out ]]; then
    test -s "$tmp/frame.png"
    (set -C; cat "$tmp/frame.png" >"$out")
fi
