#!/usr/bin/env bash
# Compare two SDK checkouts by rotating their binaries on each round.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
base=$(realpath -e "${1:?Pass the baseline SDK directory}")
out=${2:?Pass a new output TSV path}
rounds=${BENCH_ROUNDS:-21}
[[ $rounds =~ ^[1-9][0-9]*$ && ! -e $out ]]
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset BLOOD_DB DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB
export LC_ALL=C
blood --version
for side in baseline candidate; do
    sdk=$root
    if [[ $side == baseline ]]; then sdk=$base; fi
    dir=$tmp/$side
    mkdir "$dir"
    (
        cd "$sdk/scan"
        blood build scan.main --release -o "$dir/scan"
        cd "$sdk"
        export WL_SCAN="$dir/scan"
        ./assemble.sh "$dir/wlgen" "$root/tests/echo.xml"
        ./assemble.sh --server "$dir/wlserver" "$root/tests/echo.xml"
        ./assemble.sh --native "$dir/wlnative" "$root/tests/echo.xml"
    )
    mkdir "$dir/bench"
    cp "$root"/tests/bench/*.blood "$dir/bench/"
    cp -r "$root/tests/native-bench" "$dir/wirebench"
    cp -r "$root/examples/echo-server" "$dir/demo"
    (
        cd "$dir"
        echo 'Workspace { members: ["wlgen","wlserver","bench","demo","wlnative","wirebench"] }' > workspace.blood
        blood pkg lock
        blood build bench.main --release -o ./client
        blood build demo.main --release -o ./server
        blood build wirebench.main --release -o ./native
        sha256sum client server native
    )
done
for role in client server; do
    wayland-scanner -s "$role-header" < "$root/tests/echo.xml" >"$tmp/echo-$role.h"
done
wayland-scanner -s private-code < "$root/tests/echo.xml" > "$tmp/echo.c"
cc -std=c11 -O3 -Wall -Wextra -Werror -I"$tmp" "$root/tests/bench/peer.c" "$tmp/echo.c" \
    -o "$tmp/peer" $(pkg-config --cflags --libs wayland-client wayland-server)
python3 - "$tmp" "$rounds" "$out" <<'PY'
import csv, math, os, statistics, subprocess, sys
from pathlib import Path
root = Path(sys.argv[1])
if os.getenv('BENCH_CPU'):
    os.sched_setaffinity(0, {int(os.environ['BENCH_CPU'])})
samples = {}
cases = [('Blood', 'client', 'server'), ('Native', 'native', 'native')]
if os.getenv('BENCH_SPLIT') == '1':
    cases += [('Blood-client', 'client', 'C'), ('Blood-server', 'C', 'server')]
with open(sys.argv[3], 'x', newline='') as file:
    out = csv.writer(file, delimiter='\t', lineterminator='\n')
    out.writerow(['round', 'transport', 'batch', 'baseline_ns_8192', 'candidate_ns_8192'])
    for trial in range(int(sys.argv[2])):
        for transport, client, server in cases:
            for batch in ('1', '32'):
                values = {}
                for name in (('baseline', 'candidate') if trial % 2 == 0 else ('candidate', 'baseline')):
                    path = root / name
                    peers = [peer if peer == 'C' else path/peer for peer in (client, server)]
                    values[name] = int(subprocess.check_output(
                        [root/'peer', *peers, batch], timeout=12))
                    if values[name] <= 0:
                        raise ValueError('expected a positive echo duration')
                old, new = values['baseline'], values['candidate']
                out.writerow([trial+1, transport, batch, old, new])
                samples.setdefault((transport,batch), []).append((old,new))
for key, rows in samples.items():
    baseline, candidate = zip(*rows)
    a, b = (statistics.median(col)/8192000 for col in (baseline, candidate))
    rank = math.ceil(.95*len(rows))-1
    p, q = (sorted(col)[rank]/8192000 for col in (baseline, candidate))
    print(*key, f'median {a:.3f} -> {b:.3f} us ({100*(b/a-1):+.2f}%)',
          f'p95 {p:.3f} -> {q:.3f} us ({100*(q/p-1):+.2f}%)')
PY
