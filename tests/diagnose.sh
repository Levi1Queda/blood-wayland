#!/usr/bin/env bash
# Build only an independent C peer. The standalone probe runs with an empty PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
xml="$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"
wayland-scanner client-header "$xml" "$tmp/xdg-client.h"
wayland-scanner private-code "$xml" "$tmp/xdg.c"
cc -std=c11 -Wall -Werror -I"$tmp" tests/diagnose-client.c "$tmp/xdg.c" \
    $(pkg-config --cflags --libs wayland-client) -o "$tmp/external client"
cp tools/diagnose.py "$tmp/"
unset BWL_WESTON_HEIGHT
tests/weston.sh --run python3 -I - "$tmp" <<'PY'
import json, os, pathlib, subprocess, sys
tmp = pathlib.Path(sys.argv[1])
probe = [sys.executable, "-I", "diagnose.py", "--json"]

def check(command, expected, timeout=2):
    child = subprocess.run([*probe, "--timeout", str(timeout), "--", *command], cwd=tmp,
                           env={**os.environ, "PATH": ""}, capture_output=True, text=True)
    assert "private test title" not in child.stdout + child.stderr
    row = json.loads(child.stdout)
    assert row["status"] == expected, row
    assert row["ok"] == (expected == "complete") and child.returncode == int(not row["ok"]), row
    return row

app = tmp / "external client"
cli = subprocess.check_output(["./bwl", "diagnose", "--json", "--", app, "valid"])
assert json.loads(cli)["last_stage"] == "frame.done"
ok = check([app, "valid"], "complete")
assert ok["last_stage"] == "frame.done" and ok["shm"] == {"width": 640, "height": 360}
events = {row["stage"]: row for row in ok["trace"]}
assert events["configure"]["serial"] == events["ack_configure"]["serial"]
assert events["frame.done"]["callback"] == events["frame.request"]["callback"]
for mode, finding, interface, code in (
    ("omit-ack", "missing_ack_configure", "xdg_surface", 3),
    ("oversize", "geometry_exceeds_fullscreen", "xdg_wm_base", 4),
):
    row = check([app, mode], "protocol_error")
    assert row["last_stage"] == "commit.buffer" and row["finding"] == finding, row
    error = row["protocol_error"]
    assert (error["interface"], error["code"]) == (interface, code), row
    assert any(e["stage"] == "ack_configure" for e in row["trace"]) == (mode == "oversize")
check([sys.executable, "-c", "import signal;signal.pause()"], "timeout", 0.2)
check([sys.executable, "-c", "import signal;signal.raise_signal(signal.SIGTERM)"], "crash")
check([sys.executable, "-c", "print('frame.done')"], "client_closed")
print("Standalone client diagnosis passed with SHM, missing ACK, fullscreen geometry and process controls")
PY
