#!/usr/bin/env bash
set -euo pipefail
unset BLOOD_DB

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)
xdg="$protocols/stable/xdg-shell/xdg-shell.xml"
if [[ ! -f $xdg ]]; then
    echo "xdg-shell XML not found: $xdg" >&2
    exit 1
fi
first="$tmp/first"
second="$tmp/second"
GIT_DEFAULT_HASH=sha1 SOURCE_DATE_EPOCH=0 "$root/scripts/export-local-git.sh" --example "$first" "$root/tests/echo.xml" "$xdg"
GIT_DEFAULT_HASH=sha256 SOURCE_DATE_EPOCH=0 "$root/scripts/export-local-git.sh" "$second" "$root/tests/echo.xml" "$xdg"

wlgen_rev=$(git -C "$first/wlgen" rev-parse HEAD)
wlserver_rev=$(git -C "$first/wlserver" rev-parse HEAD)
if [[ $wlgen_rev != "$(git -C "$second/wlgen" rev-parse HEAD)" ||
      $wlserver_rev != "$(git -C "$second/wlserver" rev-parse HEAD)" ]]; then
    echo "repeated exports produced different package revisions" >&2
    exit 1
fi
for repo in "$first/wlgen" "$first/wlserver"; do
    git -C "$repo" show HEAD:LICENSE | cmp - "$root/LICENSE"
    if [[ -n $(git -C "$repo" status --porcelain) ]]; then
        echo "exported package is not a clean Git checkout: $repo" >&2
        exit 1
    fi
done

(
    cd "$first/app"
    grep -Fq "$wlgen_rev" package.blood
    grep -Fq "$wlserver_rev" package.blood
    ./run.sh
    blood check
    blood lint
    blood build app.main --release -o "$tmp/smoke"
    mkdir -m700 "$tmp/runtime"
    env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$tmp/runtime" timeout 8 "$tmp/smoke"
)

printf 'Reproducible local Git distribution verified: wlgen %s, wlserver %s\n' \
    "$wlgen_rev" "$wlserver_rev"
