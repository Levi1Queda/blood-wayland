#!/usr/bin/env bash
# Called from the temporary workspace built by compare.sh.
set -euo pipefail
seconds=${STRESS_SECONDS:-120}
clients=${STRESS_CLIENTS:-8}
if [[ ! $seconds =~ ^[1-9][0-9]*$ || ! $clients =~ ^[1-9][0-9]*$ ]] || ((clients > 128)); then
    echo 'Use a positive STRESS_SECONDS and 1..128 STRESS_CLIENTS.' >&2
    exit 2
fi
mkdir -m700 runtime
export XDG_RUNTIME_DIR="$PWD/runtime"
coproc HOST { exec ./server; }
pid=$HOST_PID
stop_server() {
    if [[ ${HOST_PID:-} == "$pid" ]]; then
        kill "$pid" 2>/dev/null || true
        wait "$pid" 2>/dev/null || true
    fi
}
trap stop_server EXIT
read -r -t 5 socket <&"${HOST[0]}"
[[ $socket == wayland-* && -S "$XDG_RUNTIME_DIR/$socket" ]]
export WAYLAND_DISPLAY=$socket

# Keep the server alive through successive groups of independent clients.
# Each client verifies the serial, object and payload of all 9,216 replies.
wave() {
    local pids=() i child status=0
    for ((i=0; i<clients; i++)); do
        timeout -k 1 15 ./client 32 >/dev/null &
        pids+=("$!")
    done
    for child in "${pids[@]}"; do
        wait "$child" || status=1
    done
    return "$status"
}
sample() {
    local files=(/proc/"$pid"/fd/*)
    fds=${#files[@]}
    rss=$(awk '$1=="VmRSS:" {print $2}' "/proc/$pid/status")
    [[ $rss =~ ^[1-9][0-9]*$ ]]
}
wave
sample
base_fds=$fds
base_rss=$rss
peak_rss=$rss
peak_fds=$fds
completed=0
start=$SECONDS
next=0
printf 'elapsed_s\tconnections\tchecked_echoes\trss_kib\tfds\n'
while ((SECONDS-start < seconds || completed == 0)); do
    wave
    completed=$((completed+clients))
    sample
    if ((rss > peak_rss)); then peak_rss=$rss; fi
    if ((fds > peak_fds)); then peak_fds=$fds; fi
    if ((SECONDS-start >= next)); then
        printf '%d\t%d\t%d\t%d\t%d\n' "$((SECONDS-start))" "$completed" "$((completed*9216))" "$rss" "$fds"
        next=$((next+15))
    fi
done
printf 'connections=%d echoes=%d rss_kib=%d..%d final=%d fds=%d..%d final=%d\n' \
    "$completed" "$((completed*9216))" "$base_rss" "$peak_rss" "$rss" "$base_fds" "$peak_fds" "$fds"
# Allow a wave of disconnect notifications in flight and allocator slack.
if ((peak_fds > base_fds+clients || rss > base_rss+4096)); then
    echo 'Server memory or descriptor growth exceeded the stress budget.' >&2
    exit 1
fi
