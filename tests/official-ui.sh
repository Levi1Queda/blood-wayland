#!/usr/bin/env bash
# Only the disposable workspace links the optional adapter and the pinned UI.
set -euo pipefail
version=0.0.26
if [[ ${1:-} == --compat-0.0.23 ]]; then version=0.0.23; shift; fi
external=0
if [[ ${1:-} == --external ]]; then external=1; fi
if [[ $# != 1 || ($external == 1 && $version != 0.0.26) ]]; then
    echo 'usage: tests/official-ui.sh [--compat-0.0.23] PATH_TO_BLOOD_GIT_CHECKOUT | --external' >&2
    exit 2
fi
if (( !external )); then upstream=$(realpath -e "$1"); fi
revision=5e39bf1df33b6f948a10ad29dc8060682bf0233d
unset DISPLAY WAYLAND_SOCKET WAYLAND_DISPLAY WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
tmp=$(realpath "$tmp")
trap 'rm -rf -- "$tmp"' EXIT
# Check the compiler outside the pinned SDK workspace before building anything.
actual=$(cd "$tmp" && blood --version)
if [[ $actual != "blood $version ("* ]]; then
    echo "Expected Blood $version on PATH, found $actual" >&2
    exit 1
fi
echo "$actual, official UI $revision"
if (( !external )); then git -C "$upstream" cat-file -e "$revision^{commit}"; fi
mkdir "$tmp/scan"
cp scan/*.blood "$tmp/scan/"
(cd "$tmp/scan" && blood build scan.main --release -o "$tmp/wl-scan")
WL_SCAN="$tmp/wl-scan" scripts/sdk.sh "$tmp/work"
members=
if (( !external )); then
    # Archive subtrees individually for sparse clones. Ignore uncommitted sources.
    for pkg in abi color gpu motion ui verify; do
        mkdir -p "$tmp/work/pkg/$pkg"
        git -C "$upstream" archive "$revision:pkg/$pkg" | tar -xf - -C "$tmp/work/pkg/$pkg"
    done
    members='"pkg/verify","pkg/abi","pkg/color","pkg/gpu","pkg/motion","pkg/ui","pkg/ui/authority","pkg/ui/doc","pkg/ui/handoff","pkg/ui/render_plan","pkg/ui/tokens",'
fi
mkdir "$tmp/work/wlui" "$tmp/work/uiprobe" "$tmp/work/uihost"
cp ui-adapter/*.blood "$tmp/work/wlui/"
cp tests/official-ui/client.blood "$tmp/work/uiprobe/main.blood"
cp tests/official-ui/server.blood "$tmp/work/uihost/main.blood"
(
    cd "$tmp/work"
    cat >uiprobe/package.blood <<'BLOOD'
Package {
    name: "uiprobe"
    entry: "uiprobe.main"
    deps: [
        Dep { name: "ui", allow_ffi: true }
        Dep { name: "wlgen", allow_ffi: true }
        Dep { name: "wlwindow" }
        Dep { name: "wlrender" }
        Dep { name: "wlui" }
    ]
}
BLOOD
    echo 'Package { name: "uihost", deps: [Dep { name: "wlcompositor" }, Dep { name: "wlserver", allow_ffi: true }] }' >uihost/package.blood
    sed -i 's@members: \[@members: ['"$members"'"wlui","uiprobe","uihost",@' workspace.blood
    if (( external )); then
        sed -i 's/name: "ui", allow_ffi: true/name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"]/' wlui/package.blood uiprobe/package.blood
    fi
    if pkg-config --exists xkbcommon && [[ -r /usr/share/X11/xkb/symbols/br ]]; then
        mkdir wlxkb
        cp "$root"/input/xkb/*.blood wlxkb/
        cp "$root/ui-adapter/xkb/input.inc" wlui/xkb.blood
        cp "$root/ui-adapter/xkb/counter_tests.inc" uiprobe/counter_tests.blood
        sed -i 's@members: \[@members: ["wlxkb",@' workspace.blood
        sed -i '/deps: \[/a\        Dep { name: "wlxkb", allow_ffi: true }' wlui/package.blood uiprobe/package.blood
        echo 'Testing official UI with wlxkb and Brazilian ABNT2'
    else
        echo 'SKIP optional ABNT2 input test (xkbcommon and XKB Brazil layout required)'
    fi
    blood pkg lock
    if (( external )); then
        grep -Fq "$revision" package.lock
        blood check
    fi
    blood test uiprobe/
    blood build uiprobe.main --dev -o "$tmp/counter"
    blood build uihost.main --dev -o "$tmp/host"
)
timeout -k 2 20 tests/blood-pair.sh "$tmp/host" "$tmp/counter"
