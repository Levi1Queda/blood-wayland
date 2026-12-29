#!/usr/bin/env bash
# Reproducible local benchmarks. No desktop, no network, no new dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export LC_ALL=C
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB BLOOD_DB

sections=()
if [[ $# == 0 ]]; then sections=(echo scanner); else sections=("$@"); fi
pin=${BENCH_CPU:-}
prefix=()
if [[ -n $pin ]]; then prefix=(taskset -c "$pin"); fi

blood --version
echo "cc $(cc --version | sed -n '1p')"
echo "cpu $(lscpu | awk -F: '/Model name/ {sub(/^ +/,"",$2); print $2; exit}')"
echo "blood-wayland $(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
if [[ -n $pin ]]; then echo "affinity cpu $pin"; fi

run_echo() {
    echo
    echo "=== B1 echo latency (microseconds per checked echo) ==="
    "${prefix[@]}" timeout 300 ./tests/compare.sh
}

run_local() {
    local mode=$1
    local app=scale
    if [[ $mode == shm ]]; then app=frames; fi
    local dir
    dir=$(mktemp -d "$tmp/$mode.XXXXXXXX")
    (cd scan && blood build scan.main --release -o "$dir/wl-scan")
    WL_SCAN="$dir/wl-scan" ./assemble.sh "$dir/wlgen" tests/echo.xml
    WL_SCAN="$dir/wl-scan" ./assemble.sh --server "$dir/wlserver" tests/echo.xml
    cp -r "tests/$app" "$dir/$app"
    (
        cd "$dir"
        printf 'Workspace { members: ["wlgen","wlserver","%s"] }\n' "$app" > workspace.blood
        blood pkg lock
        mkdir -m700 runtime
        export XDG_RUNTIME_DIR="$dir/runtime"
        if [[ $mode == alloc ]]; then
            "${prefix[@]}" timeout 180 blood profile scale.main --alloc --release --limit 20 --no-checksum -- 1 1
            exit
        fi
        blood build "$app.main" --release -o ./sample
        if [[ $mode == shm ]]; then
            "${prefix[@]}" timeout -k 2 180 ./sample
            exit
        fi
        client_counts=(1 8 64 256 1 1)
        object_counts=(1 1 1 1 1000 10000)
        printf 'clients\tobjects\tbind_ns\techo_ns_8192\tallocs\talloc_bytes\tcopies\trss_kib\tdestroy_ns\n'
        for round in {0..6}; do
            for offset in "${!client_counts[@]}"; do
                i=$(( (round + offset) % ${#client_counts[@]} ))
                "${prefix[@]}" timeout -k 2 20 ./sample "${client_counts[i]}" "${object_counts[i]}"
            done
        done
    )
}

run_scanner() {
    echo
    echo "=== B7 scanner generation (milliseconds, 60 XML files per mode) ==="
    (cd scan && blood build scan.main --release -o "$tmp/wl-scan") >/dev/null
    core="$(pkg-config --variable=pkgdatadir wayland-client)/wayland.xml"
    protocols=$(pkg-config --variable=pkgdatadir wayland-protocols)
    files=("$core")
    while IFS= read -r line; do files+=("$line"); done < <(find "$protocols" -name '*.xml' | LC_ALL=C sort)
    files+=(tests/echo.xml)
    echo "files ${#files[@]}"
    for mode in "" --client --server; do
        echo "mode ${mode:-raw} (5 runs, also outputs bytes)"
        for _ in 1 2 3 4 5; do
            bytes=0
            start=$(date +%s%N)
            for file in "${files[@]}"; do
                size=$("${prefix[@]}" "$tmp/wl-scan" $mode "$file" | wc -c)
                bytes=$((bytes + size))
            done
            end=$(date +%s%N)
            echo "$(( (end - start) / 1000000 )) $bytes"
        done
    done
}

for section in "${sections[@]}"; do
    case $section in
        echo) run_echo ;;
        soak) STRESS_SECONDS=${STRESS_SECONDS:-7200} STRESS_CLIENTS=${STRESS_CLIENTS:-4} "${prefix[@]}" ./tests/compare.sh --stress ;;
        stress) "${prefix[@]}" ./tests/compare.sh --stress ;;
        scale|alloc|shm) run_local "$section" ;;
        scanner) run_scanner ;;
        *) echo "unknown section: $section" >&2; exit 2 ;;
    esac
done
