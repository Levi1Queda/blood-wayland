#!/usr/bin/env bash
set -euo pipefail
unset BLOOD_DB DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export BWL_CACHE="$tmp/cache"
if [[ -n ${WL_SCAN:-} ]]; then
    WL_SCAN=$(realpath "$WL_SCAN")
    export WL_SCAN
fi
headless=0
templates=0
for option in "$@"; do
    case $option in
        --headless) headless=1 ;;
        --templates) templates=1 ;;
        *) echo "usage: tests/devtools.sh [--headless] [--templates]" >&2; exit 2 ;;
    esac
done
./bwl version
./bwl doctor --json >"$tmp/doctor"
./bwl protocols --json >"$tmp/catalog"
./bwl protocols tests/echo.xml --json >"$tmp/echo"
./bwl benchmark --runs 2 tests/echo.xml >"$tmp/bench"
./bwl compare tests/echo.xml tests/echo.xml
./bwl validate tests/echo.xml
python3 - "$tmp" <<'PY'
import json, pathlib, sys
tmp = pathlib.Path(sys.argv[1])
read = lambda name: json.loads((tmp / name).read_text())
assert read("doctor")["blood"]
assert "xdg-shell" in read("catalog")
assert read("echo")[0][0]["attributes"]["name"] == "demo"
assert len(read("bench")["elapsed_ns"]) == 2 and read("bench")["median_ns"] > 0
PY

# A scanner project with local inputs works without libwayland or pkg-config.
for dir in "$tmp/source" "$tmp/relocated"; do
    mkdir "$dir"
    cp tests/echo.xml "$dir/custom.xml"
    printf '%s\n' '{"format":1,"protocols":["custom.xml"],"interfaces":["demo_child_v1"]}' >"$dir/bwl.json"
    PKG_CONFIG_LIBDIR=/nonexistent ./bwl -C "$dir" generate --raw
    PKG_CONFIG_LIBDIR=/nonexistent ./bwl -C "$dir" validate --locked
    if grep -q demo_echo_v1 "$dir/generated/raw/protocol_0.blood"; then exit 1; fi
done
diff -r "$tmp/source" "$tmp/relocated"

project="$tmp/client project"
./bwl init "$project" --template client
bwl() { "$root/bwl" -C "$project" "$@"; }
if ./bwl init "$project" -t server 2>/dev/null; then exit 1; fi
cp tests/echo.xml "$project/custom file.xml"
bwl add 'custom file.xml'
cp "$project/bwl.json" "$tmp/original"
cp tests/echo.xml "$project/duplicate.xml"
if bwl add duplicate.xml 2>/dev/null; then exit 1; fi
cmp "$tmp/original" "$project/bwl.json"
if bwl validate --locked 2>/dev/null; then exit 1; fi
bwl generate
bwl validate --locked
out="$project/generated/client"
cp -r "$out" "$tmp/generated"
cp "$project/bwl.lock" "$tmp/first-lock"
stamp=$(stat -c %y "$out/protocol_0.blood")
bwl generate --locked | grep '0 generated, 3 cached'
cmp "$tmp/first-lock" "$project/bwl.lock"
diff -r "$tmp/generated" "$out"
bwl generate --locked -o second
diff -r "$tmp/generated" "$project/second"
printf 'tamper\n' >>"$out/protocol_1.blood"
bwl generate --locked | grep '1 generated, 2 cached'
diff -r "$tmp/generated" "$out"
sed -i 's/name="clear"/name="reset"/' "$project/custom file.xml"
if bwl generate --locked 2>/dev/null; then exit 1; fi
cmp "$tmp/first-lock" "$project/bwl.lock"
bwl generate | grep '2 generated, 1 cached'
[[ $stamp == "$(stat -c %y "$out/protocol_0.blood")" ]]
grep -q 'demo_echo_v1_request_reset' "$out/protocol_1.blood"
if cmp -s "$tmp/first-lock" "$project/bwl.lock"; then exit 1; fi
bwl generate --server --interface demo_child_v1
grep -qx 'namespace wlserver' "$project/generated/server/catalog.blood"
grep -qx 'namespace wlserver' "$project/generated/server/protocol_1.blood"
test ! -e "$project/generated/server/protocol_0.blood"
if grep -q 'demo_echo_v1' "$project/generated/server/protocol_1.blood"; then exit 1; fi
bwl remove 'custom file.xml'
bwl generate | grep '1 removed'
test ! -e "$out/protocol_1.blood"
bwl generate --raw "$root/tests/echo.xml"
grep -q 'demo_echo_v1_request_echo_args' "$project/generated/raw/protocol_0.blood"
echo "Manifest, lockfile, local XML, selector and incremental cache passed"

if ((headless)); then
    scripts/sdk.sh "$tmp/registry" inspector
    (cd "$tmp/registry" && blood test -k registry && blood build inspector.main --dev -o "$tmp/inspector")
    mkdir -m700 "$tmp/runtime"
    export XDG_RUNTIME_DIR="$tmp/runtime" WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1
    export WLR_RENDERER=pixman WLR_LIBINPUT_NO_DEVICES=1
    timeout -k 2 150 cage -- bash -eu -c '
        "$1/inspector" --once >"$1/once"
        printf "done\n" | "$1/inspector" --capture >"$1/frame"
        ./bwl inspect --json >"$1/info"
        ./bwl doctor --live --json >"$1/live"
        WAYLAND_DEBUG=1 ./bwl trace --json --duration 20 >"$1/all" 2>"$1/stderr"
        ./bwl trace --interface wl_output --message mode --direction event --json >"$1/filtered"
        ./bwl trace --limit 1 --json >"$1/last"
    ' probe "$tmp" 2>"$tmp/log" || { cat "$tmp/log" >&2; exit 1; }
    python3 - "$tmp" <<'PY'
import json, pathlib, sys
tmp = pathlib.Path(sys.argv[1])
read = lambda name: json.loads((tmp / name).read_text())
info, trace = read("info"), read("all")
assert info["globals"] and info["seats"] and info["outputs"]
assert read("live")["registry"]["wl_compositor"] >= 4
for mode in ("once", "frame"):
    assert (tmp / mode).read_text().strip() == f"inspector: {len(info['globals'])} globals"
assert info["outputs"][0]["modes"][0]["width"] > 0
assert "keyboard" in info["seats"][0]
allowed = {"direction", "interface", "object_id", "opcode", "message",
           "time_ns", "bytes", "descriptors", "version"}
assert all(set(e) == allowed for e in trace["entries"])
assert {e["direction"] for e in trace["entries"]} == {"event", "request"}
times = [e["time_ns"] for e in trace["entries"]]
assert times == sorted(times) and min(times) > 0
for row in info["outputs"] + info["seats"]:
    for key in ("name", "description", "model"):
        if row.get(key):
            assert row[key] not in (tmp / "all").read_text() + (tmp / "stderr").read_text()
filtered = read("filtered")["entries"]
assert filtered and all(e["interface"] == "wl_output" and e["direction"] == "event"
                        and e["message"] == "mode" for e in filtered)
assert len(read("last")["entries"]) == 1 and read("last")["dropped"] > 0
print(f"Cage: {len(info['globals'])} globals, {len(info['outputs'])} outputs, "
      f"{len(info['seats'])} seats, {len(times)} redacted trace records")
PY
fi
if ((templates)); then
    printf '\n// local edit survives rebuild\n' >>"$project/app/main.blood"
    cp "$project/app/main.blood" "$tmp/edited"
    bwl add 'custom file.xml'
    bwl generate
    cat >"$project/app/custom_tests.blood" <<'BLOOD'
namespace inspect

test "the app consumes its edited XML" {
    assert wlgen.demo_echo_v1_request_reset_opcode == 2
    assert wlgen.demo_echo_v1_request_reset_since == 2
    assert wlgen.demo_echo_v1_request_reset_values().is_empty()
}
BLOOD
    bwl build --locked
    bwl test --locked
    cmp "$project/app/main.blood" "$tmp/edited"
    test -x "$project/build/app"
    for name in server window app panel compositor; do
        project="$tmp/$name"
        ./bwl init "$project" --template "$name"
        bwl build
        test -x "$project/build/app"
        bwl validate --locked
    done
    echo "Built all six project templates"
fi
