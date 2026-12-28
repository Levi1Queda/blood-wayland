#!/usr/bin/env bash
# Compare the public Blood APIs and an independent C pair using one protocol.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
land=
port=
stress=0
if [[ $# == 2 && $1 == --bloodland ]]; then
    land=$(realpath -- "$2")
elif [[ $# == 2 && $1 == --libwayland-blood ]]; then
    port=$(realpath -- "$2")
elif [[ $# == 1 && $1 == --stress ]]; then
    stress=1
elif (( $# )); then
    echo 'usage: tests/compare.sh [--bloodland CHECKOUT | --libwayland-blood CHECKOUT | --stress]' >&2
    exit 2
fi
rounds=${BENCH_ROUNDS:-7}
[[ $rounds =~ ^[1-9][0-9]*$ ]] && ((rounds % 2)) || { echo 'BENCH_ROUNDS must be a positive odd number' >&2; exit 2; }
samples=
if [[ -n ${BENCH_TSV:-} && $stress == 0 ]]; then
    samples=$BENCH_TSV
    if [[ $samples != /* ]]; then samples=$PWD/$samples; fi
    if [[ -e $samples || -L $samples ]]; then echo "Output already exists: $samples" >&2; exit 1; fi
fi
cd "$root"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LC_ALL=C
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB BLOOD_DB
ulimit -c 0

blood --version
cc --version | sed -n '1p'
wayland-scanner --version
for role in client server; do
    echo "wayland-$role $(pkg-config --modversion "wayland-$role")"
    if command -v nm >/dev/null; then
        # Count code symbols, excluding data such as wl_surface_interface.
        so="$(pkg-config --variable=libdir "wayland-$role")/libwayland-$role.so"
        nm -D --defined-only "$so" | awk '$2=="T" && $3~/^wl_/ {print $3}' | sort -u >"$tmp/exported"
        awk -F'"' '/= "wl_/ {print $2}' "$role/native.blood" | sort -u >"$tmp/used"
        comm -23 "$tmp/used" "$tmp/exported" >"$tmp/missing"
        if [[ -s $tmp/missing ]]; then cat "$tmp/missing" >&2; exit 1; fi
        echo "$role: $(wc -l <"$tmp/used") direct imports, $(wc -l <"$tmp/exported") exported wl_* functions"
    fi
    wayland-scanner -s "$role-header" < tests/echo.xml >"$tmp/echo-$role.h"
done
wayland-scanner -s private-code < tests/echo.xml >"$tmp/echo.c"
cc -std=c11 -O3 -Wall -Wextra -Werror -I"$tmp" tests/bench/peer.c "$tmp/echo.c" \
    -o "$tmp/peer" $(pkg-config --cflags --libs wayland-client wayland-server)

(cd scan && blood build scan.main --release -o "$tmp/wl-scan")
WL_SCAN="$tmp/wl-scan" ./assemble.sh "$tmp/wlgen" tests/echo.xml
WL_SCAN="$tmp/wl-scan" ./assemble.sh --server "$tmp/wlserver" tests/echo.xml
mkdir "$tmp/bench"
cp tests/bench/*.blood "$tmp/bench/"
cp -r examples/echo-server "$tmp/demo"
if [[ -n $land ]]; then
    revision=accc40dd81067bc0e2747779275d8f215b69b584
    mkdir -p "$tmp/land/adapter"
    git -C "$land" archive "$revision" scanner wayland | tar -x -C "$tmp/land"
    cp tests/bloodland/main.blood "$tmp/land/adapter/"
    (
        cd "$tmp/land"
        # Regenerate the upstream scanner's XML lock for Blood 0.0.23.
        mv scanner/package.lock scanner.lock.019
        (cd scanner && blood pkg lock && blood build scanner.main --release -o ../scanner-bin)
        ./scanner-bin wayland "$(pkg-config --variable=pkgdatadir wayland-client)/wayland.xml" "$root/tests/echo.xml"
        sed -i '/^    test_deps:/d' wayland/package.blood
        echo 'Workspace { members: ["wayland","adapter"] }' > workspace.blood
        echo 'Package { name: "adapter", entry: "adapter.main", deps: [Dep { name: "wayland", allow_ffi: true }] }' > adapter/package.blood
        blood pkg lock
        blood build adapter.main --release -o ./echo
    )
    echo "Bloodland $revision"
fi
if [[ -n $port ]]; then
    revision=62082a193da23414ef19616a7362713cb2c8ba13
    mkdir "$tmp/port"
    git -C "$port" archive "$revision" package.blood package.lock native src scanner cabi/include \
        examples/package.blood examples/src/globals.blood LICENSE |
        tar -x -C "$tmp/port"
    (
        cd "$tmp/port"
        echo 'Workspace { members: [".","scanner","examples"], toolchain: "0.0.23" }' > workspace.blood
        blood pkg fetch
        blood build wayland.scanner.main --release -o ./scanner-bin
        for role in client server; do
            ./scanner-bin "blood-$role" "wayland.examples.echo_$role" "$root/tests/echo.xml" "examples/src/$role.blood"
        done
        cp "$root/tests/libwayland-blood/main_tests.blood" examples/src/main.blood
        blood build wayland.examples.echo.main --release -o ./echo
    )
    echo "libwayland-blood $revision"
fi
cd "$tmp"
echo 'Workspace { members: ["wlgen","wlserver","bench","demo"] }' > workspace.blood
blood pkg lock
blood check
blood lint
blood build bench.main --release -o ./client
blood build demo.main --release -o ./server
if ((stress)); then
    bash "$root/tests/bench/stress.sh"
    exit
fi

# Rotate process combinations to reduce bias from machine load over time.
names=(C Blood)
clients=(C ./client)
servers=(C ./server)
if [[ ${BENCH_NATIVE:-0} == 1 ]]; then
    WL_SCAN="$tmp/wl-scan" "$root/assemble.sh" --native "$tmp/wlnative" "$root/tests/echo.xml"
    cp -r "$root/tests/native-bench" "$tmp/wirebench"
    echo 'Workspace { members: ["wlnative","wirebench"] }' > workspace.blood
    blood pkg lock
    blood check
    blood lint
    blood build wirebench.main --release -o ./native
    names+=(Native)
    clients+=(./native)
    servers+=(./native)
fi
if [[ -n $land ]]; then
    names+=(Bloodland)
    clients+=(./land/echo)
    servers+=(./land/echo)
fi
if [[ -n $port ]]; then
    names+=(Port)
    clients+=(./port/echo)
    servers+=(./port/echo)
fi
sides=${#names[@]}
pairs=$((sides*sides))
printf 'round\tclient\tserver\tbatch\techo_ns_8192\n' > echo.tsv
for ((round=0; round<rounds; round++)); do
    for ((offset=0; offset<pairs; offset++)); do
        i=$(( (round + offset) % pairs ))
        client=$((i % sides))
        server=$((i / sides))
        for batch in 1 32; do
            ns=$(timeout -k 1 12 ./peer "${clients[client]}" "${servers[server]}" "$batch")
            [[ $ns =~ ^[1-9][0-9]*$ ]]
            echo "$ns" >>"sample-$i-$batch"
            printf '%s\t%s\t%s\t%s\t%s\n' "$round" "${names[client]}" "${names[server]}" "$batch" "$ns" >> echo.tsv
        done
    done
done
if [[ -n $samples ]]; then (set -C; cat echo.tsv > "$samples"); fi
echo "Microseconds per checked echo, $rounds runs of 8192 after 1024 warmups each"
printf '%-10s %-10s %5s %10s %10s %10s\n' client server batch min median max
for batch in 1 32; do
    for ((i=0; i<pairs; i++)); do
        sort -n "sample-$i-$batch" | awk -v n="$rounds" -v c="${names[i%sides]}" -v s="${names[i/sides]}" -v b="$batch" '
            {us[NR]=$1/8192000}
            END {
                if (NR != n) exit 1
                printf "%-10s %-10s %5d %10.3f %10.3f %10.3f\n", c,s,b,us[1],us[(n+1)/2],us[n]
            }'
    done
done
