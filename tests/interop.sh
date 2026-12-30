#!/usr/bin/env bash
# The two implementations run in separate processes over private sockets.
set -euo pipefail
revision=61fefe76a2be861da8c8dadbf5ef705277ae30a8
current=0
series=0.1.5
extra=()
bench=0
peer=
usage() {
    echo 'usage: tests/interop.sh [--current|--v015|--v018] [--bench] (--fetch | PATH_TO_BWL_CHECKOUT)' >&2
    exit 2
}
for arg in "$@"; do
    case $arg in
        --current|--v015|--v018)
            (( !current )) || usage
            current=1
            revision=aa7d38f68448aaf0fcc33115183c6bf0edb7e929
            if [[ $arg == --current ]]; then
                series=0.1.6
                revision=335d45f87b1c9036a18ca0253fdb9b46f4ddc1f4
            fi
            extra=(compositor_{outputs,seat_ext,security,surface_ext,toplevels,workspaces}.blood
                   protocols_ext_types.blood world_types.blood)
            if [[ $arg == --v018 ]]; then
                series=0.1.8
                revision=c2fad922707dc11ca03b377faafd6f76bd6e63de
                extra+=(compositor_input_grants.blood compositor_seats.blood input_grant_types.blood seat_types.blood)
            fi
            ;;
        --bench) bench=1 ;;
        --fetch) [[ -z $peer ]] || usage; peer=--fetch ;;
        -*) usage ;;
        *) [[ -z $peer ]] || usage; peer=$(realpath -- "$arg") ;;
    esac
done
[[ -n $peer ]] || usage
if (( bench && ! current )); then usage; fi
echo "ribelo/bwl $revision"
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG DBUS_SESSION_BUS_ADDRESS BLOOD_DB
if [[ $peer == --fetch ]]; then
    peer="$tmp/upstream"
    git init -q --object-format=sha1 "$peer"
    git -C "$peer" fetch -q --no-tags --depth=1 https://github.com/ribelo/bwl.git "$revision"
fi
land=
port=
if [[ -n ${MATRIX_PEERS:-} ]]; then
    (( bench )) || usage
    land=$(realpath -e "$MATRIX_PEERS/land")
    port=$(realpath -e "$MATRIX_PEERS/port")
    unset BLOOD_RT_SCRUB
    . tests/bench/peers.sh "$series"
fi
mkdir "$tmp/bwl"
# Use the upstream transport and runtime verbatim. Omit its XML tool and
# test suite, which have additional package dependencies.
git -C "$peer" archive "$revision" LICENSE package.blood c proto \
    client.blood client_types.blood compositor.blood compositor_types.blood \
    dmabuf.blood object_map.blood scm.blood seat.blood server.blood \
    shm.blood surface.blood transport.blood wire.blood "${extra[@]}" | tar -x -C "$tmp/bwl"
(
    cd "$tmp/bwl"
    sed -i '/^    deps: \[/,/^    \]/d; /^    test_deps: \[/,/^    \]/d' package.blood
    for role in compositor client; do
        cp "$root/tests/interop/$role.blood" main.blood
        blood build bwl.main --release -o "$tmp/bwl-$role"
    done
    if (( current )); then
        cp "$root/tests/interop/scale.blood" main.blood
        blood build bwl.main --release -o "$tmp/bwl-scale"
    fi
    if (( bench )); then
        cp "$root/tests/bwl-peer/echo.blood" main.blood
        blood build bwl.main --release -o "$tmp/bwl-echo"
    fi
)
(cd scan && blood build scan.main --release -o "$tmp/wl-scan")
export WL_SCAN="$tmp/wl-scan"
xdg="$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"
protocols=("$xdg")
members='"wlgen","wlserver","window","headless"'
if (( bench )); then
    ./assemble.sh --native "$tmp/wlnative" tests/echo.xml
    cp -r tests/native-bench "$tmp/wirebench"
    members+=',"wlnative","wirebench"'
    protocols+=(tests/echo.xml)
    members+=',"bench","demo"'
    cp -r examples/echo-server "$tmp/demo"
    mkdir "$tmp/bench"
    cp tests/bench/*.blood "$tmp/bench/"
fi
./assemble.sh "$tmp/wlgen" "${protocols[@]}"
./assemble.sh --server "$tmp/wlserver" "${protocols[@]}"
cp -r examples/window "$tmp/window"
cp -r examples/headless-server "$tmp/headless"
(
    cd "$tmp"
    echo "Workspace { members: [$members] }" > workspace.blood
    blood pkg lock
    blood build window.main --release -o ./client
    blood build headless.main --release -o ./server
    if (( bench )); then
        blood build wirebench.main --release -o ./native-echo
        blood build bench.main --release -o ./echo-client
        blood build demo.main --release -o ./echo-server
    fi
)
timeout -k 2 15 tests/blood-pair.sh "$tmp/bwl-compositor" "$tmp/client" | tee "$tmp/frames"
grep -qx 'frame 640x360 XRGB8888' "$tmp/frames"
grep -qx 'buffers released, window closed' "$tmp/frames"
grep -qx 'bwl captured 640x360' "$tmp/frames"
grep -qx 'frame 321x181 XRGB8888' "$tmp/frames"
grep -qx 'bwl captured 321x181' "$tmp/frames"
timeout -k 2 15 tests/blood-pair.sh "$tmp/server" "$tmp/bwl-client" | tee "$tmp/reverse"
grep -qx 'bwl: frame and close verified' "$tmp/reverse"
grep -qx 'Blood compositor: 640x360, SHM pixels and close verified' "$tmp/reverse"

if (( current )); then
    BWL_SCALE_CLIENT="$tmp/bwl-scale" examples/headless-scale.sh --release
fi
if [[ -n ${ABI_PORT:-} ]]; then
    tests/bench/abi.sh "$tmp" "$(realpath -e "$ABI_PORT")" "$series"
fi
if (( bench )); then
    for role in client server; do
        wayland-scanner -s "$role-header" < tests/echo.xml >"$tmp/echo-$role.h"
    done
    wayland-scanner -s private-code < tests/echo.xml >"$tmp/echo.c"
    cc -std=c11 -O3 -Wall -Wextra -Werror -I"$tmp" tests/bench/peer.c "$tmp/echo.c" \
        -o "$tmp/peer" $(pkg-config --cflags --libs wayland-client wayland-server)
    cd "$tmp"
    printf 'round\tclient\tserver\tbatch\techo_ns_8192\n'
    measure() {
        local ns
        ns=$(timeout -k 1 12 ./peer "$1" "$2" "$batch")
        [[ $ns =~ ^[1-9][0-9]*$ ]]
        printf '%s\t%s\t%s\t%s\t%s\n' "$round" "$3" "$4" "$batch" "$ns"
    }
    rounds=${BENCH_ROUNDS:-9}
    [[ $rounds =~ ^[1-9][0-9]*$ ]] && (( rounds % 2 )) || { echo 'Expected odd BENCH_ROUNDS' >&2; exit 2; }
    labels=(C SDK Native bwl)
    clients=(C ./echo-client ./native-echo ./bwl-echo)
    servers=(C ./echo-server ./native-echo ./bwl-echo)
    if [[ -n $land ]]; then
        labels+=(Bloodland Port)
        clients+=(./land/echo ./port/echo)
        servers+=(./land/echo ./port/echo)
    fi
    n=${#labels[@]}
    pairs=$((n*n))
    for ((round=1; round<=rounds; round++)); do
        for ((offset=0; offset<pairs; offset++)); do
            pair=$(( ((round-1)*(n-1)+offset)%pairs ))
            client=$((pair%n))
            server=$((pair/n))
            for batch in 1 32; do
                measure "${clients[client]}" "${servers[server]}" "${labels[client]}" "${labels[server]}"
            done
        done
    done
fi
