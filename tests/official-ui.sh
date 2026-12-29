#!/usr/bin/env bash
# Use the user's existing checkout as a read-only source of the official
# packages. The external consumer and all declarations live in a temp tree.
set -euo pipefail
if [[ $# != 1 ]]; then echo 'usage: tests/official-ui.sh PATH_TO_BLOOD_GIT_CHECKOUT' >&2; exit 2; fi
upstream=$(realpath -e "$1")
revision=5e39bf1df33b6f948a10ad29dc8060682bf0233d
unset DISPLAY WAYLAND_SOCKET WAYLAND_DISPLAY WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
blood --version | grep -F 'blood 0.0.26 ('
scripts/sdk.sh "$tmp/work"
# Archive the six subtrees individually so sparse clones never need the
# rest of the compiler repository, or any uncommitted files.
for pkg in abi color gpu motion ui verify; do
    mkdir -p "$tmp/work/pkg/$pkg"
    git -C "$upstream" archive "$revision:pkg/$pkg" | tar -xf - -C "$tmp/work/pkg/$pkg"
done
mkdir "$tmp/work/uiprobe" "$tmp/work/uihost"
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
    ]
}
BLOOD
    echo 'Package { name: "uihost", deps: [Dep { name: "wlcompositor" }, Dep { name: "wlserver", allow_ffi: true }] }' >uihost/package.blood
    sed -i 's@members: \[@members: ["pkg/verify","pkg/abi","pkg/color","pkg/gpu","pkg/motion","pkg/ui","pkg/ui/authority","pkg/ui/doc","pkg/ui/handoff","pkg/ui/render_plan","pkg/ui/tokens","uiprobe","uihost",@' workspace.blood
    blood pkg lock
    blood build uiprobe.main --dev -o "$tmp/button"
    blood build uihost.main --dev -o "$tmp/host"
)
timeout -k 2 20 tests/blood-pair.sh "$tmp/host" "$tmp/button"
