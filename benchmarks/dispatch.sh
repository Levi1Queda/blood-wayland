#!/usr/bin/env bash
# Compare the same checked echo workload with owned and reusable batches.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
unset BLOOD_DB DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG BLOOD_RT_SCRUB
if [[ -z ${WL_SCAN:-} ]]; then
    (cd scan && blood build scan.main --release -o "$tmp/scan") >&2
    export WL_SCAN="$tmp/scan"
fi
./assemble.sh "$tmp/wlgen" tests/echo.xml
./assemble.sh --server "$tmp/wlserver" tests/echo.xml
cp -r tests/scale "$tmp/scale"
cd "$tmp"
echo 'Workspace { members: ["wlgen","wlserver","scale"] }' >workspace.blood
blood pkg lock >&2
blood build scale.main --release -o ./owned >&2
# Keep tests/scale usable against old tags. Change only storage, never the
# checks, transport, payload, timing boundaries or operation count.
sed -e 's/proxy: wlgen.Proxy, count: u32/proxy: wlgen.Proxy, mut a: wlserver.Batch, mut b: wlgen.Batch, count: u32/' \
    -e '/let proxy = proxies\[objects-1\]/a\        let a = wlserver.Batch.new()\n        let b = wlgen.Batch.new()' \
    -e 's/echo(mut host,mut c,proxy,/echo(mut host,mut c,proxy,mut a,mut b,/' \
    -e 's/c.send(proxy,wlgen.demo_echo_v1_request_echo_opcode,\[.Uint(sent),.Text("wayland")\])?/let args: [wlgen.Value; 2] = [.Uint(sent),.Text("wayland")]\n            c.send_args(proxy,wlgen.demo_echo_v1_request_echo_opcode,args)?/' \
    -e 's/let requests = host.dispatch(500)?/host.dispatch_into(500,mut a)?\n            let requests = a.events()/' \
    -e 's/let replies = c.dispatch(500)?/c.dispatch_into(500,mut b)?\n            let replies = b.events()/' \
    "$root/tests/scale/main.blood" >scale/main.blood
blood check >&2
blood lint >&2
blood build scale.main --release -o ./reuse >&2
mkdir -m700 runtime
export XDG_RUNTIME_DIR=$PWD/runtime
printf 'round\tstorage\tclients\tobjects\tbind_ns\techo_ns_8192\tallocs\talloc_bytes\tcopies\trss_kib\tdestroy_ns\n'
for round in {1..9}; do
    modes=(owned reuse)
    if ((round % 2)); then modes=(reuse owned); fi
    for mode in "${modes[@]}"; do
        for pair in '1 1' '100 1' '1 10000'; do
            read -r clients objects <<<"$pair"
            printf '%s\t%s\t' "$round" "$mode"
            timeout 20 "./$mode" "$clients" "$objects"
        done
    done
done
