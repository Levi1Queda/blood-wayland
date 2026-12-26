#!/usr/bin/env bash
# Compare the public Blood APIs and an independent C pair using one protocol.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export LC_ALL=C
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB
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
cd "$tmp"
echo 'Workspace { members: ["wlgen","wlserver","bench","demo"] }' > workspace.blood
blood pkg lock
blood check
blood lint
blood build bench.main --release -o ./client
blood build demo.main --release -o ./server

# Rotate process combinations to reduce bias from machine load over time.
clients=(C ./client C ./client)
servers=(C C ./server ./server)
for round in {0..6}; do
    for offset in {0..3}; do
        i=$(( (round + offset) % 4 ))
        for batch in 1 32; do
            ns=$(timeout -k 1 12 ./peer "${clients[i]}" "${servers[i]}" "$batch")
            [[ $ns =~ ^[1-9][0-9]*$ ]]
            echo "$ns" >>"sample-$i-$batch"
        done
    done
done
echo 'Microseconds per checked echo, 7 runs of 8192 after 1024 warmups each'
printf '%-8s %-8s %5s %10s %10s %10s\n' client server batch min median max
for batch in 1 32; do
    for i in {0..3}; do
        sort -n "sample-$i-$batch" | awk -v c="${clients[i]}" -v s="${servers[i]}" -v b="$batch" '
            {us[NR]=$1/8192000}
            END {
                if (NR != 7) exit 1
                printf "%-8s %-8s %5d %10.3f %10.3f %10.3f\n", c=="C"?"C":"Blood", s=="C"?"C":"Blood", b,us[1],us[4],us[7]
            }'
    done
done
