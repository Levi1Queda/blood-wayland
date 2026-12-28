"""Capture genuine client pixels from a private Cage compositor.

python3 scripts/showcase.py NEW_DIRECTORY /absolute/path/to/wpet
A directory containing prebuilt executables can be supplied via BWL_BIN.
"""
import os
from pathlib import Path
import select
import subprocess as sp
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
APPS = ("desktop", "panel", "paint", "notes", "viewer", "monitor", "clipboard")


def run(*args, **env):
    sp.run(args, check=True, env={**os.environ, **env}, timeout=180)


def wait_line(proc, token):
    if not select.select([proc.stdout], [], [], 12)[0]:
        raise TimeoutError(f"waiting for {token}")
    line = proc.stdout.readline().decode().strip()
    if token not in line:
        raise RuntimeError(f"expected {token!r}, got {line!r}")
    print(line, flush=True)
    return line


def capture(dest, wpet, binaries, runtime):
    if Path(os.environ["XDG_RUNTIME_DIR"]) != runtime or not (runtime / "isolated").is_file():
        raise RuntimeError("missing private display")
    processes = []

    def spawn(*args, display=None):
        env = dict(os.environ)
        if display:
            env["WAYLAND_DISPLAY"] = display
        p = sp.Popen(args, stdin=sp.PIPE, stdout=sp.PIPE, env=env)
        processes.append(p)
        return p

    try:
        display = "blood-showcase"
        desktop = spawn(binaries / "desktop", "--nested", "--socket", display,
                        "--capture", runtime / "frame", "--after", "4", "--until-idle")
        wait_line(desktop, display)
        windows = []
        for app, token in (("panel", "layer=true"), ("paint", "frame paint"), ("notes", "frame notes")):
            p = spawn(binaries / app, "--capture", display=display)
            wait_line(p, token)
            windows.append(p)
        pet = spawn(wpet, display=display)
        wait_line(desktop, "4 surfaces")
        # Take a sequence of actual outer frames, giving the nested output
        # time to reach Cage. A blocked fourth client cannot fake this gate.
        for i in range(30):
            select.select([], [], [], 0.1)
            if pet.poll() is not None or desktop.poll() is not None:
                raise RuntimeError("showcase client exited during capture")
            run("grim", runtime / f"shot{i:02d}.png")
        run("ffmpeg", "-nostdin", "-v", "error", "-framerate", "8", "-i", runtime / "shot%02d.png",
            "-filter_complex", "scale=800:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse",
            "-loop", "0", dest / "desktop.gif")
        with (dest / "desktop.png").open("xb") as f:
            f.write((runtime / "shot12.png").read_bytes())
        pet.terminate()
        pet.wait(timeout=5)
        for p in windows:
            p.stdin.write(b"done\n")
            p.stdin.flush()
            if p.wait(timeout=5):
                raise RuntimeError("window shutdown failed")
        if desktop.wait(timeout=6):
            raise RuntimeError("desktop shutdown failed")
        for app in APPS[2:]:
            p = spawn(binaries / app, "--capture")
            wait_line(p, "frame")
            run("grim", dest / f"{app}.png")
            p.stdin.write(b"done\n")
            p.stdin.flush()
            if p.wait(timeout=6):
                raise RuntimeError(f"{app} shutdown failed")
        (runtime / "complete").touch()
    finally:
        for p in reversed(processes):
            if p.poll() is None:
                p.terminate()
                p.wait(timeout=4)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    dest, wpet = (Path(x).resolve() for x in sys.argv[1:])
    dest.mkdir()
    with tempfile.TemporaryDirectory() as temp:
        runtime = Path(temp)
        (runtime / "isolated").touch()
        if "BWL_BIN" in os.environ:
            binaries = Path(os.environ["BWL_BIN"]).resolve()
        else:
            binaries = runtime / "bin"
            binaries.mkdir()
            sdk = runtime / "sdk"
            run(ROOT / "scripts/sdk.sh", sdk, *APPS)
            for name in APPS:
                sp.run(["blood", "build", name + ".main", "--release", "-o", binaries / name],
                       cwd=sdk, check=True, timeout=180)
        for key in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "WAYLAND_DEBUG", "DBUS_SESSION_BUS_ADDRESS"):
            os.environ.pop(key, None)
        run("cage", "--", sys.executable, Path(__file__).resolve(), "--private", dest, wpet, binaries, runtime,
            XDG_RUNTIME_DIR=str(runtime), WLR_BACKENDS="headless", WLR_HEADLESS_OUTPUTS="1",
            WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1")
        if not (runtime / "complete").exists():
            sys.exit("capture incomplete")


if __name__ == "__main__":
    if len(sys.argv) == 6 and sys.argv[1] == "--private":
        capture(*(Path(x) for x in sys.argv[2:]))
    else:
        main()
