#!/usr/bin/env bash
set -euo pipefail
# Each generated package and consumer belongs to its own compiler workspace.
unset BLOOD_DB
cd "$(dirname "$0")/.."
root=$PWD
profile=--dev
live=0
headless=0
weston=0
shm_client=()
while (( $# )); do
    option=$1
    shift
    case "$option" in
        --release) profile=--release ;;
        --live) live=1 ;;
        --headless) headless=1 ;;
        --weston) weston=1 ;;
        --shm-client)
            if (( ! $# )); then echo 'expected --shm-client COMMAND [ARGS...]' >&2; exit 2; fi
            shm_client=("$@")
            break
            ;;
        *) echo "unknown option: $option" >&2; exit 2 ;;
    esac
done
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
core="$(pkg-config --variable=pkgdatadir wayland-client)/wayland.xml"
protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)
blood --version
echo "Blood build profile $profile"
for lib in wayland-client wayland-server wayland-protocols; do
    echo "$lib $(pkg-config --modversion "$lib")"
done
(cd scan && blood test "$profile" && blood check && blood lint && blood build scan.main "$profile" -o "$tmp/wl-scan")
mkdir "$tmp/standalone"
echo 'Package { name: "wlgen" }' > "$tmp/standalone/package.blood"
fixtures=(tests/echo.xml "$protocols/stable/xdg-shell/xdg-shell.xml"
    "$protocols/stable/linux-dmabuf/linux-dmabuf-v1.xml"
    "$protocols/stable/viewporter/viewporter.xml"
    "$protocols/staging/fractional-scale/fractional-scale-v1.xml")
WL_SCAN="$tmp/wl-scan" ./assemble.sh "$tmp/wlgen" "${fixtures[@]}"
"$tmp/wl-scan" --client tests/echo.xml | cmp - "$tmp/wlgen/protocol_1.blood"
WL_SCAN="$tmp/wl-scan" ./assemble.sh --server "$tmp/wlserver" "${fixtures[@]}"
"$tmp/wl-scan" --server tests/echo.xml | sed 's/^namespace wlgen$/namespace wlserver/' | cmp - "$tmp/wlserver/protocol_1.blood"
files=("$core" "$protocols/stable/xdg-shell/xdg-shell.xml" "$protocols/staging/ext-workspace/ext-workspace-v1.xml" tests/echo.xml)
if [[ ${ALL_PROTOCOLS:-0} == 1 ]]; then
    mkdir "$tmp/legacy"
    echo 'Package { name: "wlgen" }' > "$tmp/legacy/package.blood"
    files=("$core" "$protocols"/*/*/*.xml protocols/wlr-*.xml tests/echo.xml)
fi
interfaces=0
messages=0
notices=0
for file in "${files[@]}"; do
    # Some unstable protocols reuse stable interface names. Check them separately.
    dest=standalone
    if [[ $file == */unstable/* ]]; then dest=legacy; fi
    out="$tmp/$dest/$(basename "$file" .xml | tr - _).blood"
    "$tmp/wl-scan" "$file" > "$out"
    "$tmp/wl-scan" "$file" | cmp - "$out"
    wayland-scanner -s private-code < "$file" | awk -f tests/protocol.awk | LC_ALL=C sort > "$tmp/reference"
    grep -q '^message ' "$tmp/reference"
    for mode in raw client server; do
        source=$out
        if [[ $mode != raw ]]; then
            source="$tmp/$mode.generated"
            "$tmp/wl-scan" "--$mode" "$file" > "$source"
        fi
        awk -f tests/protocol.awk "$source" | LC_ALL=C sort > "$tmp/generated"
        diff -u --label "wayland-scanner $file" --label "wl-scan $mode $file" "$tmp/reference" "$tmp/generated"
    done
    count=$(grep -c '^message ' "$tmp/reference")
    messages=$((messages + count))
    interfaces=$((interfaces + $(grep -c '^interface ' "$tmp/reference")))
    if grep -q '^notice ' "$tmp/reference"; then notices=$((notices+1)); fi
    echo "$(basename "$file"): $count messages"
done
echo "Matched ${#files[@]} XMLs, $interfaces interfaces, $messages messages and $notices notices in all three modes"
if [[ -d "$tmp/legacy" ]]; then
    (cd "$tmp/legacy" && blood check && blood lint)
    extras=("$protocols"/{stable,staging}/*/*.xml)
    echo "Assembling core and ${#extras[@]} stable/staging protocols for both sides"
    WL_SCAN="$tmp/wl-scan" ./assemble.sh "$tmp/all-client" "${extras[@]}"
    WL_SCAN="$tmp/wl-scan" ./assemble.sh --server "$tmp/all-server" "${extras[@]}"
    (cd "$tmp/all-client" && blood check && blood lint)
    (cd "$tmp/all-server" && blood check && blood lint)
fi
(cd "$tmp/standalone" && blood check && blood lint)

# Cross-check the generated ABI in both directions. The installed scanner
# and the system C compiler are used only by the independent reference peers.
wayland-scanner -s server-header < tests/echo.xml > "$tmp/echo-server.h"
wayland-scanner -s client-header < tests/echo.xml > "$tmp/echo-client.h"
wayland-scanner -s private-code < tests/echo.xml > "$tmp/echo.c"
for role in client server; do
    cc -std=c11 -Wall -Wextra -Werror -I"$tmp" "tests/echo-$role.c" "$tmp/echo.c" \
        -o "$tmp/echo-$role" $(pkg-config --cflags --libs "wayland-$role")
done
xdg="$protocols/stable/xdg-shell/xdg-shell.xml"
wayland-scanner -s server-header < "$xdg" > "$tmp/xdg-server.h"
wayland-scanner -s private-code < "$xdg" > "$tmp/xdg.c"
cc -std=c11 -Wall -Wextra -Werror -I"$tmp" tests/window-server.c "$tmp/xdg.c" \
    -o "$tmp/window-server" $(pkg-config --cflags --libs wayland-server)

# Lock real dependencies in temporary repositories. Consumers get only the
# callbacks needed by the side(s) they import, without access to private FFI.
prepare_lib() (
    cd "$tmp/$1"
    blood check
    blood lint
    git init -q --object-format=sha1
    cmp "$root/LICENSE" LICENSE
    git add -- LICENSE *.blood
    git -c user.name=Scanner -c user.email=scanner@example.invalid commit -qm fixture
)
prepare_lib wlgen
prepare_lib wlserver
client_rev=$(git -C "$tmp/wlgen" rev-parse HEAD)
server_rev=$(git -C "$tmp/wlserver" rev-parse HEAD)
build_consumer() (
    name=$1
    dir="$tmp/app-$name"
    mkdir "$dir"
    cp "$root/$2/"*.blood "$dir/"
    if [[ $name == multi ]]; then cp "$root/examples/poll/step.blood" "$dir/"; fi
    cd "$dir"
    {
        echo "Package {"
        echo "    name: \"$name\""
        echo "    entry: \"$name.main\""
        if [[ $name == multi ]]; then echo '    ffi: Ffi { symbols: ["poll","raise","fcntl"] }'; fi
        echo "    deps: ["
        if [[ $4 == client || $4 == client-bench || $4 == both ]]; then
            cat <<END
        Dep { name: "wlgen", source: .Git { url: "file://$tmp/wlgen", rev: "$client_rev" }, allow_ffi: true, allow_callbacks: ["wlgen_dispatch"] }
END
        fi
        if [[ $4 == server || $4 == both ]]; then
            cat <<END
        Dep { name: "wlserver", source: .Git { url: "file://$tmp/wlserver", rev: "$server_rev" }, allow_ffi: true, allow_callbacks: ["wlserver_connect","wlserver_disconnect","wlserver_bind","wlserver_request","wlserver_release","wlserver_global_filter","wlserver_timer","wlserver_signal","wlserver_fd"] }
END
        fi
        echo '    ]'
        echo '}'
    } >package.blood
    blood pkg lock
    if [[ $4 == client ]]; then blood test "$profile"; fi
    blood check
    blood lint
    blood build "$name.main" "$profile" -o "$tmp/$3"
)
build_consumer client tests/consumer inspect client
build_consumer window examples/window sunset client
build_consumer demo examples/echo-server blood-server server
build_consumer headless examples/headless-server blood-compositor server
build_consumer multi tests/multi multi both

# Cookbook programs are extracted verbatim and built as Git consumers.
build_doc() (
    name=$1
    dir="$tmp/doc-$name"
    mkdir "$dir"
    awk -v ns="$name" '
        /^```blood$/ { block=1; next }
        /^```$/ { block=copy=0 }
        block && $0=="namespace " ns { copy=1 }
        copy { print }' "$root/docs/COOKBOOK.md" > "$dir/main.blood"
    test -s "$dir/main.blood"
    cd "$dir"
    {
        echo "Package {"
        echo "    name: \"$name\""
        echo "    entry: \"$name.main\""
        echo "    deps: ["
        echo "        Dep { name: \"wlgen\", source: .Git { url: \"file://$tmp/wlgen\", rev: \"$client_rev\" }, allow_ffi: true, allow_callbacks: [\"wlgen_dispatch\"] }"
        echo "        Dep { name: \"wlserver\", source: .Git { url: \"file://$tmp/wlserver\", rev: \"$server_rev\" }, allow_ffi: true, allow_callbacks: [\"wlserver_connect\",\"wlserver_disconnect\",\"wlserver_bind\",\"wlserver_request\",\"wlserver_release\",\"wlserver_global_filter\",\"wlserver_timer\",\"wlserver_signal\",\"wlserver_fd\"] }"
        echo "    ]"
        echo "}"
    } >package.blood
    blood pkg lock
    blood check
    blood lint
    blood build "$name.main" "$profile" -o "$tmp/doc-$name-bin"
)
for name in registry cookbook_client private_server; do build_doc "$name"; done
timeout -k 2 10 "$root/tests/blood-pair.sh" "$tmp/doc-private_server-bin" "$tmp/doc-cookbook_client-bin" | tee "$tmp/cookbook"
grep -qx '7 hello' "$tmp/cookbook"
echo "Cookbook: private server and typed client exchanged an echo"

# The echo guide programs must work when copied verbatim into clean packages.
if [[ $profile == --release ]]; then
    for name in demo client; do
        (
            mkdir "$tmp/doc-$name"
            cd "$tmp/doc-$name"
            cp "$tmp/app-$name/package.blood" .
            awk -v ns="$name" '
                /^```blood$/ { block=1; next }
                /^```$/ { block=copy=0 }
                block && $0=="namespace " ns { copy=1 }
                copy { print }' "$root/docs/ECHO.md" >main.blood
            test -s main.blood
            blood pkg lock
            blood check
            blood lint
            blood build "$name.main" "$profile" -o "$tmp/guide-$name"
        )
    done
    timeout -k 2 10 "$root/tests/blood-pair.sh" "$tmp/guide-demo" "$tmp/guide-client"
    echo "Echo guide: client and server examples exchanged an echo"
fi
timeout 6 "$tmp/echo-client" "$tmp/blood-server"
mkdir -m700 "$tmp/runtime"
# Low descriptor ceiling to detect leaks across 128 reconnects.
(ulimit -Sn 64; env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$tmp/runtime" timeout 25 "$tmp/multi")
echo "Private display: viewporter and fractional-scale-v1 negotiated and released"
test -z "$(ls -A "$tmp/runtime")"
if [[ ${PROFILE_ALLOC:-0} == 1 ]]; then
    (cd "$tmp/app-multi" && env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET XDG_RUNTIME_DIR="$tmp/runtime" \
        timeout 180 blood profile multi.main --alloc --release --limit 20)
    # The compiler leaves a blood-jobserver directory under XDG_RUNTIME_DIR.
    test -z "$(find "$tmp/runtime" -maxdepth 1 -name 'wayland-*' -print -quit)"
fi
timeout -k 2 15 "$root/tests/blood-pair.sh" "$tmp/blood-compositor" "$tmp/sunset" | tee "$tmp/pair"
grep -qx 'frame 640x360 XRGB8888' "$tmp/pair"
grep -qx 'buffers released, window closed' "$tmp/pair"
grep -qx 'Blood compositor: 640x360, SHM pixels and close verified' "$tmp/pair"
timeout 10 "$tmp/window-server" "$tmp/sunset"
timeout 6 "$tmp/echo-server" "$tmp/inspect" 2 1
timeout 6 "$tmp/echo-server" "$tmp/inspect" 1 2
timeout 6 "$tmp/echo-server" "$tmp/inspect" 2 2
timeout 6 "$tmp/echo-server" "$tmp/inspect" 0 1
timeout 6 "$tmp/echo-server" "$tmp/inspect" 1 0
status=0
env -u WAYLAND_SOCKET WAYLAND_DISPLAY="$tmp/missing" timeout 5 "$tmp/inspect" 2>"$tmp/error" || status=$?
if [[ $status != 1 ]]; then
    cat "$tmp/error" >&2
    echo "unexpected status for missing display: $status" >&2
    exit 1
fi
echo "missing display: connection rejected"
if (( headless )); then "$root/tests/headless.sh" "$tmp/sunset"; fi
if (( weston )); then "$root/tests/weston.sh" "$tmp/sunset"; fi
if [[ $profile == --release ]] || (( ${#shm_client[@]} )); then
    build_consumer probe tests/probe probe server
    if (( ! ${#shm_client[@]} )); then shm_client=("$tmp/sunset"); fi
    timeout -k 2 15 "$root/tests/blood-pair.sh" "$tmp/probe" "${shm_client[@]}"
fi
if (( live )); then
    timeout 5 "$tmp/inspect" >"$tmp/globals"
    grep -qx wl_compositor "$tmp/globals"
    echo "registry: $(wc -l < "$tmp/globals") globals"
fi

# Only isolated sockets. Optional EGL probes have their own explicit gate.
export WL_SCAN="$tmp/wl-scan"
if command -v python3 >/dev/null; then
    tests/scanner.sh
    tests/extensions.sh "$profile"
else
    echo 'SKIP scanner CLI JSON and security-context peer checks (Python 3 unavailable)'
fi
build_consumer bench tests/bench typed-bench client-bench
SDK_SERVER="$tmp/blood-compositor" SDK_CLIENT="$tmp/typed-bench" NATIVE_CAGE="$headless" NATIVE_WESTON="$weston" tests/native.sh "$profile"
tests/compositor.sh "$profile"
if [[ $profile == --release ]]; then
    examples/headless-scale.sh "$profile"
    tests/window-sdk.sh "$profile"
    PROBE="$tmp/probe" SUNSET="$tmp/sunset" tests/sdk.sh "$profile"
    if command -v python3 >/dev/null; then
        opts=()
        if (( headless )); then opts+=(--headless); fi
        tests/devtools.sh "${opts[@]}"
    else
        echo 'SKIP bwl CLI smoke (Python 3 unavailable)'
    fi
fi
