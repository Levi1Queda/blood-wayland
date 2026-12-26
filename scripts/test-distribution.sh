#!/usr/bin/env bash
set -euo pipefail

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
SOURCE_DATE_EPOCH=0 "$root/scripts/export-local-git.sh" "$first" "$root/tests/echo.xml" "$xdg"
SOURCE_DATE_EPOCH=0 "$root/scripts/export-local-git.sh" "$second" "$root/tests/echo.xml" "$xdg"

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

mapfile -t wlgen_callbacks < <(sed -n 's/.*@c_symbol("\([^"]*\)").*/\1/p' "$root/client/native.blood" | LC_ALL=C sort)
mapfile -t wlserver_callbacks < <(sed -n 's/.*@c_symbol("\([^"]*\)").*/\1/p' "$root/server/native.blood" | LC_ALL=C sort)
if ((${#wlgen_callbacks[@]} == 0 || ${#wlserver_callbacks[@]} == 0)); then
    echo "could not find the package callback declarations" >&2
    exit 1
fi
format_callbacks() {
    local first=1 callback
    for callback in "$@"; do
        if ((first)); then first=0; else printf ','; fi
        printf '"%s"' "$callback"
    done
}

consumer="$tmp/consumer"
mkdir -- "$consumer"
cat > "$consumer/main.blood" <<'EOF'
namespace distribution_smoke

pub fn main() fails { wlgen.Error, wlserver.Error } {
    provide { wlgen.Native, wlserver.Native } {
        let server = wlserver.Server.open()?
        defer server.close()
        let _ = server.publish(wlserver.demo_echo_v1_interface(),2)?
        let name = server.listen_auto()?
        let c = wlgen.Connection.open_named(name)?
        defer c.close()
        assert c.flush()?
        let _ = server.dispatch(500)?
        let _ = server.dispatch(500)?
        server.flush()
        let _ = c.dispatch(500)?
        assert c.globals().len() == 1 && c.globals()[0].name == "demo_echo_v1"
    }
}
EOF
{
    cat <<'EOF'
Package {
    name: "distribution_smoke"
    entry: "distribution_smoke.main"
    deps: [
EOF
    printf '        Dep { name: "wlgen", source: .Git { url: "file://%s/wlgen", rev: "%s" }, allow_ffi: true, allow_callbacks: [%s] }\n' \
        "$first" "$wlgen_rev" "$(format_callbacks "${wlgen_callbacks[@]}")"
    printf '        Dep { name: "wlserver", source: .Git { url: "file://%s/wlserver", rev: "%s" }, allow_ffi: true, allow_callbacks: [%s] }\n' \
        "$first" "$wlserver_rev" "$(format_callbacks "${wlserver_callbacks[@]}")"
    cat <<'EOF'
    ]
}
EOF
} > "$consumer/package.blood"

(
    cd -- "$consumer"
    blood pkg lock
    blood check
    blood lint
    blood build distribution_smoke.main --release -o "$tmp/smoke"
    mkdir -m700 "$tmp/runtime"
    env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$tmp/runtime" timeout 8 "$tmp/smoke"
)

printf 'Reproducible local Git distribution verified: wlgen %s, wlserver %s\n' \
    "$wlgen_rev" "$wlserver_rev"
