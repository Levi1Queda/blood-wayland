"""Check simultaneous active clients and sample /proc on a private display."""
import os
from pathlib import Path
import select
import subprocess as sp
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
COUNT = 100


def ready(process):
    if not select.select([process.stdout], [], [], 12)[0]:
        raise TimeoutError("client or server startup stalled")
    return process.stdout.readline().decode().strip()


def stats(server):
    path = Path("/proc") / str(server.pid)
    raw = (path / "stat").read_text().split()
    return (time.monotonic_ns(), int(raw[13]) + int(raw[14]),
            int(raw[23]) * os.sysconf("SC_PAGE_SIZE") // 1024, len(list((path / "fd").iterdir())))


def main(tmp):
    for key in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "DISPLAY", "WAYLAND_DEBUG", "BLOOD_DB", "BLOOD_RT_SCRUB"):
        os.environ.pop(key, None)
    os.environ["XDG_RUNTIME_DIR"] = str(tmp)
    sp.run([ROOT / "scripts/sdk.sh", tmp / "work", "bench", "echo-server"], check=True,
           env={**os.environ, "SDK_EXAMPLE_DIR": str(tmp / "apps"), "SDK_EXTRA_XML": str(ROOT / "tests/echo.xml")},
           stdout=sys.stderr)
    for name, entry in (("client", "bench"), ("server", "demo")):
        sp.run(["blood", "build", entry + ".main", "--release", "-o", tmp / name],
               cwd=tmp / "work", check=True, stdout=sys.stderr)
    clients = []
    server = sp.Popen([tmp / "server"], stdout=sp.PIPE)
    try:
        socket = ready(server)
        if not socket.startswith("wayland-") or not (tmp / socket).is_socket():
            raise RuntimeError("missing server socket")
        os.environ["WAYLAND_DISPLAY"] = socket
        before = stats(server)
        for _ in range(COUNT):
            p = sp.Popen([tmp / "client", "32", "--barrier"], stdin=sp.PIPE, stdout=sp.PIPE)
            clients.append(p)
            if ready(p) != "ready":
                raise RuntimeError("client did not pass 1,024 warmup checks")
        idle = stats(server)
        if idle[3] < before[3] + COUNT or any(p.poll() is not None for p in clients):
            raise RuntimeError("clients did not stay connected")
        # Wait for a possible server failure during the fixed idle interval.
        if select.select([server.stdout], [], [], 5)[0]:
            raise RuntimeError("unexpected server output or EOF")
        start = stats(server)
        for p in clients:
            p.stdin.write(b"go\n")
            p.stdin.close()
        times = []
        for p in clients:
            result = ready(p)
            if p.wait(timeout=10) or not result.isdigit():
                raise RuntimeError("client verification failed")
            times.append(int(result))
        end = stats(server)
        print("phase\twall_ns\tserver_cpu_ticks\trss_kib\tfds\tticks_per_sec\tchecked_echoes")
        for phase, sample, n in (("initial", before, 0), ("connected", idle, 1024*COUNT),
                                 ("idle", start, 0), ("completed", end, 8192*COUNT)):
            print(phase, sample[0]-before[0], sample[1]-before[1], sample[2], sample[3],
                  os.sysconf("SC_CLK_TCK"), n, sep="\t")
        print("client\tchecked_8192_ns")
        for i, ns in enumerate(times):
            print(i, ns, sep="\t")
    finally:
        for p in [*clients, server]:
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=3)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        tmp = Path(directory)
        (tmp / "apps").mkdir()
        (tmp / "apps/bench").symlink_to(ROOT / "tests/bench")
        (tmp / "apps/echo-server").symlink_to(ROOT / "examples/echo-server")
        main(tmp)
