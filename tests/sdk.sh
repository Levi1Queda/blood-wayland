#!/usr/bin/env bash
# Offline high-level API gate. Every test gets private sockets.
set -euo pipefail
unset WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS DISPLAY BLOOD_DB
root=$(cd -- "$(dirname "$0")/.." && pwd -P)
cd "$root"
profile=${1:---dev}
case $profile in --dev|--release) ;; *) exit 2 ;; esac
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
examples=(desktop hello multiwindow paint panel viewer clipboard monitor inspector)
if pkg-config --exists xkbcommon && [[ -r /usr/share/X11/xkb/symbols/br ]]; then
    examples+=(notes)
else
    echo 'SKIP optional wlxkb and Notes (xkbcommon and XKB Brazil layout required)'
fi
if [[ -z ${SUNSET:-} ]]; then examples+=(window); fi
scripts/sdk.sh "$tmp/sdk" "${examples[@]}"
cp -r tests/desktop_parent "$tmp/sdk/"
(
    cd "$tmp/sdk"
    sed -i 's/members: \[/members: ["desktop_parent",/' workspace.blood
    blood pkg lock
    blood test "$profile"
    blood check
    blood lint
    for example in "${examples[@]}"; do
        blood build "$example.main" "$profile" -o "$tmp/$example"
    done
    blood build desktop_parent.main "$profile" -o "$tmp/parent"
)
[[ $(wc -l <examples/hello/main.blood) -lt 20 ]]
[[ $(cat examples/desktop/*.blood | wc -l) -lt 300 ]]
if ldd "$tmp/hello" | grep -E 'lib(EGL|GLES|wayland-server|xkbcommon)'; then exit 1; fi
if [[ -n ${PROBE:-} ]]; then
    timeout -k 2 15 tests/blood-pair.sh "$PROBE" "$tmp/hello" | grep 'SHM client presented 640x360'
fi
cat >"$tmp/host" <<'SH'
#!/usr/bin/env bash
exec "$(dirname "$0")/desktop" --headless --until-idle
SH
chmod +x "$tmp/host"
run_client() {
    timeout -k 2 20 tests/blood-pair.sh "$tmp/host" "$@"
}
run_client "$tmp/multiwindow" --once | grep 'two windows, independent close'
run_client "$tmp/panel" --once | grep 'panel layer=true'
run_client "$tmp/panel" --test-switch | grep "workspace 3 active"
run_client "$tmp/paint" --export "$tmp/drawing.ppm"
run_client "$tmp/viewer" --once "$tmp/drawing.ppm" | grep 'frame viewer 768x480'
run_client "$tmp/monitor" --once
run_client "$tmp/inspector" --once
if [[ -x $tmp/notes ]]; then run_client "$tmp/notes" --once; fi
timeout -k 2 25 tests/clipboard.sh "$tmp/desktop" "$tmp/clipboard"
for early in 0 1; do
    echo "Testing nested desktop startup (close before configure=$early)"
    CLOSE_BEFORE_CONFIGURE=$early timeout -k 2 10 tests/blood-pair.sh \
        "$tmp/parent" "$tmp/desktop" --nested --socket blood-inner
done
timeout -k 2 35 tests/compositor-desktop.sh "$tmp/desktop" "${SUNSET:-$tmp/window}" "${WPET:-}"
