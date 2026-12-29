"""Record a private Blood desktop and take individual screenshots in Cage.

python3 scripts/showcase.py NEW_DIRECTORY /absolute/path/to/wpet
BWL_BIN can point to prebuilt clients and the capture-only record binary.
"""
import hashlib
import json
import os
import shutil
from pathlib import Path
import select
import subprocess as sp
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
APPS = ("panel", "paint", "notes", "viewer", "monitor", "clipboard")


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


def sdk_version():
    return sp.check_output([ROOT / "bwl", "version"], text=True).split()[-1]


def capture(dest, wpet, binaries, runtime):
    if Path(os.environ["XDG_RUNTIME_DIR"]) != runtime or not (runtime / "isolated").is_file():
        raise RuntimeError("missing private display")
    processes = []

    def spawn(*args, display=None):
        env = dict(os.environ)
        if display:
            env["WAYLAND_DISPLAY"] = display
        p = sp.Popen(args, stdin=sp.PIPE, stdout=sp.PIPE, env=env, bufsize=0)
        processes.append(p)
        return p

    try:
        display = "blood-showcase"
        desktop = spawn(binaries / "record")
        wait_line(desktop, display)
        for number, name in enumerate(APPS[:3], 1):
            args = ["--sample"] if name == "notes" else []
            spawn(binaries / name, *args, display=display)
            wait_line(desktop, f"ready {number}")
        spawn(wpet, "--pass-through", display=display)
        wait_line(desktop, "ready 4")
        # Consume the compositor's BGRA stream. Take the still after the
        # last focus change, when the title and version are both visible.
        sp.run(["ffmpeg", "-nostdin", "-v", "error", "-xerror",
                "-f", "rawvideo", "-pix_fmt", "bgra", "-s", "1280x720",
                "-framerate", "20", "-i", "-",
                "-filter_complex", "split=3[still][a][b];[still]select=eq(n\\,150)[png];"
                "[a]palettegen=stats_mode=single[p];[b][p]paletteuse=new=1:dither=none[gif]",
                "-map", "[gif]", "-loop", "0", dest / "desktop.gif",
                "-map", "[png]", "-frames:v", "1", dest / "desktop.png"],
               stdin=desktop.stdout, check=True, timeout=60)
        for proc in processes:
            if proc.wait(timeout=5):
                raise RuntimeError(f"capture process failed: {proc.args[0]}")
        for app in APPS[1:]:
            p = spawn(binaries / app, "--capture")
            message = wait_line(p, "frame")
            if app == "notes":
                version = sdk_version()
                if message != f"frame notes {version}":
                    raise RuntimeError(f"Notes does not match the SDK: {message}")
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
                try:
                    p.wait(timeout=4)
                except sp.TimeoutExpired:
                    p.kill()
                    p.wait()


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
            run(ROOT / "scripts/sdk.sh", sdk, "desktop", *APPS)
            (sdk / "desktop/nested.blood").unlink()
            # Use the real desktop controls with a scripted capture entry point.
            shutil.copyfile(ROOT / "scripts/showcase.blood", sdk / "desktop/main.blood")
            for name in (*APPS, "desktop"):
                target = "record" if name == "desktop" else name
                sp.run(["blood", "build", name + ".main", "--release", "-o", binaries / target],
                       cwd=sdk, check=True, timeout=180)
        for key in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "WAYLAND_DEBUG", "DBUS_SESSION_BUS_ADDRESS"):
            os.environ.pop(key, None)
        run("cage", "--", sys.executable, Path(__file__).resolve(), "--private", dest, wpet, binaries, runtime,
            XDG_RUNTIME_DIR=str(runtime), WLR_BACKENDS="headless", WLR_HEADLESS_OUTPUTS="1",
            WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1")
        if not (runtime / "complete").exists():
            sys.exit("capture incomplete")
        files = ("desktop.gif", "desktop.png", "notes.png")
        manifest = {"version": sdk_version(), "sha256": {
            name: hashlib.sha256((dest / name).read_bytes()).hexdigest() for name in files}}
        (dest / "capture.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    if len(sys.argv) == 6 and sys.argv[1] == "--private":
        capture(*(Path(x) for x in sys.argv[2:]))
    else:
        main()
