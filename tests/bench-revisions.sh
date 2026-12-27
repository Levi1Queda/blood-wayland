#!/usr/bin/env bash
# Reuse this checkout's benchmark programs across pinned SDK revisions.
set -euo pipefail
if (( $# < 3 )); then
    echo 'usage: tests/bench-revisions.sh OUTPUT_DIR REVISION REVISION [REVISION ...]' >&2
    exit 2
fi
output=$(realpath -m -- "$1")
shift
if [[ -e $output || -L $output ]]; then echo "output already exists: $output" >&2; exit 1; fi
cd -- "$(dirname -- "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LC_ALL=C BLOOD_NO_VERDICT_CACHE=1
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB BLOOD_DB
ulimit -c 0
pin=()
if [[ -n ${BENCH_CPU:-} ]]; then pin=(taskset -c "$BENCH_CPU"); fi
fixture=$root
if [[ -n ${BENCH_ECHO_REF:-} ]]; then
    fixture="$tmp/fixture"
    mkdir "$fixture"
    ref=$(git rev-parse --verify --end-of-options "$BENCH_ECHO_REF^{commit}")
    git archive "$ref" -- tests/bench examples/echo-server | tar -x -C "$fixture"
fi

for role in client server; do
    wayland-scanner -s "$role-header" < tests/echo.xml > "$tmp/echo-$role.h"
done
wayland-scanner -s private-code < tests/echo.xml > "$tmp/echo.c"
cc -std=c11 -O3 -Wall -Wextra -Werror -I"$tmp" tests/bench/peer.c "$tmp/echo.c" \
    -o "$tmp/peer" $(pkg-config --cflags --libs wayland-client wayland-server)

revisions=("$@")
printf 'revision\tcommit\n' > "$tmp/revisions.tsv"
for index in "${!revisions[@]}"; do
    rev=${revisions[index]}
    commit=$(git rev-parse --verify --end-of-options "$rev^{commit}")
    printf '%s\t%s\n' "$rev" "$commit" >> "$tmp/revisions.tsv"
    sdk="$tmp/sdk-$index"
    build="$tmp/build-$index"
    mkdir "$sdk" "$build"
    # Generated wrappers and private marshalling functions evolve together.
    git archive "$commit" -- assemble.sh client server shared scan LICENSE | tar -x -C "$sdk"
    (cd "$sdk/scan" && blood build scan.main --release -o "$sdk/wl-scan")
    WL_SCAN="$sdk/wl-scan" "$sdk/assemble.sh" "$build/wlgen" "$root/tests/echo.xml"
    WL_SCAN="$sdk/wl-scan" "$sdk/assemble.sh" --server "$build/wlserver" "$root/tests/echo.xml"
    cp -r tests/scale "$build/scale"
    mkdir "$build/bench"
    cp "$fixture"/tests/bench/*.blood "$build/bench/"
    cp -r "$fixture/examples/echo-server" "$build/demo"
    (
        cd "$build"
        echo 'Workspace { members: ["wlgen","wlserver","scale","bench","demo"] }' > workspace.blood
        blood pkg lock
        blood build scale.main --release -o ./sample
        blood build bench.main --release -o ./client
        blood build demo.main --release -o ./server
        mkdir -m700 runtime
    )
done

printf 'variant\tround\tclients\tobjects\tbind_ns\techo_ns_8192\tallocs\talloc_bytes\tcopies\trss_kib\tdestroy_ns\n' > "$tmp/scale.tsv"
printf 'variant\tround\tclient\tserver\tbatch\techo_ns_8192\n' > "$tmp/echo.tsv"
client_counts=(1 8 64 256 1 1)
object_counts=(1 1 1 1 1000 10000)
clients=(C Blood C Blood)
servers=(C C Blood Blood)
for round in {0..6}; do
    order=("${!revisions[@]}")
    if ((round%2)); then order=("${order[-1]}" "${order[@]:0:${#order[@]}-1}"); fi
    for offset in "${!client_counts[@]}"; do
        i=$(( (round + offset) % ${#client_counts[@]} ))
        for index in "${order[@]}"; do
            build="$tmp/build-$index"
            row=$(XDG_RUNTIME_DIR="$build/runtime" "${pin[@]}" timeout -k 2 20 \
                "$build/sample" "${client_counts[i]}" "${object_counts[i]}")
            printf '%s\t%s\t%s\n' "${revisions[index]}" "$round" "$row" >> "$tmp/scale.tsv"
        done
    done
    for offset in "${!clients[@]}"; do
        i=$(( (round + offset) % ${#clients[@]} ))
        for batch in 1 32; do
            for index in "${order[@]}"; do
                build="$tmp/build-$index"
                client=C
                server=C
                if [[ ${clients[i]} == Blood ]]; then client="$build/client"; fi
                if [[ ${servers[i]} == Blood ]]; then server="$build/server"; fi
                ns=$("${pin[@]}" timeout -k 1 12 "$tmp/peer" "$client" "$server" "$batch")
                [[ $ns =~ ^[1-9][0-9]*$ ]]
                printf '%s\t%s\t%s\t%s\t%s\t%s\n' "${revisions[index]}" "$round" \
                    "${clients[i]}" "${servers[i]}" "$batch" "$ns" >> "$tmp/echo.tsv"
            done
        done
    done
done

mkdir -- "$output"
cp -- "$tmp/echo.tsv" "$tmp/scale.tsv" "$tmp/revisions.tsv" "$output/"
printf 'Benchmark samples written to %s\n' "$output"
