"""Local build and inspection tools. Protocol semantics live in scan/."""
import argparse
from functools import lru_cache
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = Path("bwl.json")
LOCK = Path("bwl.lock")
TEMPLATES = {"client": "inspect", "server": "echo-server", "window": "window",
             "app": "hello", "panel": "panel", "compositor": "desktop"}
LAYER = ROOT / "protocols/wlr-layer-shell-unstable-v1.xml"
BUNDLED = sorted(LAYER.parent.glob("wlr-*.xml"))
TOOLCHAIN = re.search(r'toolchain:\s*"([^"]+)"', (ROOT / "workspace.blood").read_text())[1]
VERSION = re.search(r'version:\s*"([^"]+)"', (ROOT / "scan/package.blood").read_text())[1]


def run(*args, cwd=None, env=None, capture=False):
    result = subprocess.run(args, cwd=cwd, env=env, check=True,
                            stdout=subprocess.PIPE if capture else sys.stderr)
    return result.stdout if capture else None


def read(*args):
    return run(*args, capture=True).decode().strip()


def encoded(data):
    return (json.dumps(data, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode()


def digest(data):
    return hashlib.sha256(data).hexdigest()


def sources(*dirs):
    files = sorted(f for name in dirs for f in (ROOT / name).glob("*")
                   if f.suffix in (".blood", ".inc") and not f.name.endswith("_tests.blood"))
    return digest(encoded({str(f.relative_to(ROOT)): digest(f.read_bytes()) for f in files}))


def write(path, data):
    """Publish atomically and preserve the timestamp of byte-identical files."""
    if path.is_symlink():
        raise ValueError(f"refusing symlink {path}")
    if path.is_file() and path.read_bytes() == data:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data)
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def core():
    if os.getenv("WAYLAND_XML"):
        return Path(os.environ["WAYLAND_XML"]).absolute()
    return Path(read("pkg-config", "--variable=pkgdatadir", "wayland-client")) / "wayland.xml"


@lru_cache(maxsize=1)
def installed():
    base = Path(read("pkg-config", "--variable=pkgdatadir", "wayland-protocols"))
    if not base.is_absolute():
        raise ValueError("invalid wayland-protocols data directory")
    return {"core": core(), **{p.stem: p for p in BUNDLED},
            **{p.stem: p for p in sorted(base.glob("*/*/*.xml"))}}


@lru_cache(maxsize=2)
def binary(name):
    """Keep executable caches outside projects. Each compiler runs in a fresh workspace."""
    if name == "wl-scan" and os.getenv("WL_SCAN"):
        path = shutil.which(os.environ["WL_SCAN"])
        if not path:
            raise ValueError("WL_SCAN must name an executable")
        return Path(path).resolve()
    cache = Path(os.environ.get("BWL_CACHE", Path(os.environ.get(
        "XDG_CACHE_HOME", Path.home() / ".cache")) / "blood-wayland")).absolute()
    scanner = sources("scan")
    key = [read("blood", "--version"), scanner, digest((ROOT / "workspace.blood").read_bytes())]
    if name == "probe":
        key.extend([sources("client", "shared", "tools/probe"),
                    digest((ROOT / "assemble.sh").read_bytes()), digest(core().read_bytes()),
                    digest(binary("wl-scan").read_bytes())])
    target = cache / (name + "-" + digest(encoded(key)))
    if target.is_file():
        return target
    cache.mkdir(parents=True, exist_ok=True, mode=0o700)
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        work = Path(tmp)
        if name == "probe":
            run(ROOT / "assemble.sh", work / "wlgen", env={
                **os.environ, "WL_SCAN": str(binary("wl-scan")), "WAYLAND_XML": str(core())})
            shutil.copytree(ROOT / "tools/probe", work / "probe")
            (work / "workspace.blood").write_text('Workspace { members: ["wlgen","probe"] }\n')
            run("blood", "pkg", "lock", cwd=work)
            entry = "probe.main"
        else:
            (work / "scan").mkdir()
            for source in (ROOT / "scan").glob("*.blood"):
                shutil.copyfile(source, work / "scan" / source.name)
            shutil.copyfile(ROOT / "workspace.blood", work / "workspace.blood")
            entry = "scan.main"
        run("blood", "build", entry, "--release", "-o", work / "binary", cwd=work)
        os.replace(work / "binary", target)
    return target


def init(args):
    folder = args.directory
    template = args.template
    source = ROOT / "examples" / TEMPLATES[template]
    if not (source / "package.blood").is_file() or not (source / "main.blood").is_file():
        raise ValueError(f"missing example {source}")
    folder.mkdir(parents=True)
    app = folder / "app"
    app.mkdir()
    for path in source.glob("*.blood"):
        shutil.copyfile(path, app / path.name)
    protocols = ["core"]
    if template == "server":
        (folder / "protocols").mkdir()
        shutil.copyfile(ROOT / "tests/echo.xml", folder / "protocols/echo.xml")
        protocols.append("protocols/echo.xml")
    if template in ("window", "app", "panel", "compositor"):
        protocols.append("xdg-shell")
    if template in ("panel", "compositor"):
        protocols.append(LAYER.stem)
    write(folder / MANIFEST, encoded({"format": 1, "template": template,
                                      "protocols": protocols, "interfaces": []}))
    write(folder / ".gitignore", b"/generated/\n/build/\n")
    print(f"Created {template} project in {folder}")


def strings(value):
    return (isinstance(value, list) and all(isinstance(v, str) and v and
            not any(c in v for c in "\r\n\0") for v in value)
            and len(value) == len(set(value)))


def project():
    data = json.loads(MANIFEST.read_text())
    if (not isinstance(data, dict) or data.get("format") != 1 or
            not strings(data.get("protocols")) or not data["protocols"] or
            ("template" in data and (not isinstance(data["template"], str) or
             data["template"] not in TEMPLATES or "core" not in data["protocols"])) or
            not strings(data.get("interfaces", [])) or
            set(data) - {"format", "template", "protocols", "interfaces"}):
        raise ValueError("invalid bwl.json (expected format 1, unique protocols, optional interfaces and a valid template with core for apps)")
    return data


def resolve(names):
    catalog = None
    files = []
    for name in names:
        if name == "core":
            path = core()
        elif name.endswith(".xml"):
            path = Path(name).absolute()
        else:
            if catalog is None:
                catalog = installed()
            if name not in catalog:
                raise ValueError(f"unknown protocol {name!r}, see bwl protocols")
            path = catalog[name]
        if not path.is_file() or any(c in str(path) for c in "\r\n"):
            raise ValueError(f"invalid XML path {path}")
        if path in files:
            raise ValueError(f"duplicate protocol {name}")
        files.append(path)
    return files


def select(interfaces):
    return [arg for name in interfaces for arg in ("--interface", name)]


def update(args):
    data = project()
    names = data["protocols"]
    for name in args.protocols:
        if name.endswith(".xml"):
            name = os.path.relpath(name)
        if args.command == "add":
            if name in names:
                raise ValueError(f"already in manifest: {name}")
            names.append(name)
        else:
            if (name == "core" and "template" in data) or name not in names:
                raise ValueError(f"cannot remove {name}")
            names.remove(name)
    files = resolve(names)
    run(binary("wl-scan"), "--validate", *select(data.get("interfaces", [])), *files)
    write(MANIFEST, encoded(data))


def sdk_protocols():
    return list(dict.fromkeys(Path(line).stem for side in ("client", "server")
                              for line in (ROOT / f"protocols/{side}.list").read_text().splitlines()))


def lockfile(data, files, locked):
    # Include SDK XML used implicitly by scripts/sdk.sh, even when the user
    # selects a smaller set for standalone binding generation.
    dependencies = []
    if "template" in data:
        library = installed()
        defaults = sdk_protocols()
        dependencies = [{"name": key, "sha256": digest(library[key].read_bytes())}
                        for key in ("core", *defaults, *(p.stem for p in BUNDLED))]
    inputs = [{"name": os.path.relpath(p) if n.endswith(".xml") else n,
               "sha256": digest(p.read_bytes())} for n, p in zip(data["protocols"], files)]
    content = encoded({"format": 1, "sdk": VERSION, "generator": sources("scan"),
                       "protocols": inputs, "interfaces": data.get("interfaces", []),
                       "sdk_protocols": dependencies})
    if locked and (not LOCK.is_file() or LOCK.read_bytes() != content):
        raise ValueError("bwl.lock missing or out of date, run bwl generate to review the update")
    return content


def build(args):
    data = project()
    if "template" not in data:
        raise ValueError("scanner-only manifest, use bwl generate or bwl validate")
    files = resolve(data["protocols"])
    lock = lockfile(data, files, args.locked)
    scanner = binary("wl-scan")
    run(scanner, "--validate", *select(data.get("interfaces", [])), *files)
    manifest = Path("app/package.blood").read_text()
    entry = re.search(r'\bentry:\s*"([a-zA-Z_][.a-zA-Z_0-9]*)"', manifest)
    if not entry:
        raise ValueError("missing entry in app/package.blood")
    env = {**os.environ, "WL_SCAN": str(scanner), "SDK_EXAMPLE_DIR": str(Path.cwd()),
           "WAYLAND_XML": str(core()), "SDK_EXTRA_XML": "\n".join(
               str(p) for name, p in zip(data["protocols"], files) if name != "core")}
    # Template lockfiles describe the standard bundle. Do not inherit a
    # manual request for a privileged extra package from the caller.
    env.pop("SDK_SECURITY_CONTEXT", None)
    dest = Path("build/app")
    dest.parent.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=dest.parent.resolve()) as tmp:
        work = Path(tmp) / "workspace"
        run(ROOT / "scripts/sdk.sh", work, "app", env=env)
        if args.command == "test":
            run("blood", "check", cwd=work)
            run("blood", "test", cwd=work)
        else:
            profile = "--release" if args.release else "--dev"
            run("blood", "build", entry[1], profile, "-o", work / "binary", cwd=work)
            os.replace(work / "binary", dest)
            print(dest)
    if not args.locked:
        write(LOCK, lock)


def generate(args):
    data = None if args.files else project()
    if not data and args.locked:
        raise ValueError("--locked requires project inputs")
    files = resolve(data["protocols"] if data else args.files)
    lock = lockfile(data, files, args.locked) if data else None
    interfaces = args.interface or (data or {}).get("interfaces", [])
    scanner = binary("wl-scan")
    options = select(interfaces)
    mode = args.mode
    folder = args.out or Path("generated") / mode
    state = folder / ".bwl-cache.json"
    if folder.is_symlink() or state.is_symlink():
        raise ValueError(f"refusing symlink inside {folder}")
    previous = {}
    if state.exists():
        previous = json.loads(state.read_text())
        if not isinstance(previous, dict) or any(
            not re.fullmatch(r"(protocol_[0-9]+|catalog)\.blood", f) or
            not isinstance(entry, dict) or set(entry) != {"key", "sha256"}
            for f, entry in previous.items()
        ):
            raise ValueError(f"invalid generator cache {state}")
    elif folder.exists() and any(folder.iterdir()):
        raise ValueError(f"output directory is not empty: {folder}")
    hashes = [digest(p.read_bytes()) for p in files]
    signature = digest(scanner.read_bytes())
    # The catalog checks all external references. A raw standalone file may
    # refer to symbols supplied by another package.
    tasks = {}
    if mode != "raw":
        tasks["catalog.blood"] = (["--catalog", *options, *files], [hashes, options])
    elif data:
        run(scanner, "--validate", *options, *files)
    selected = None
    if interfaces:
        rows = json.loads(run(scanner, "--describe", *options, *files, capture=True))
        selected = [[d["path"] for d in file if d["kind"] == "interface"] for file in rows]
    for i, path in enumerate(files):
        if selected is not None and not selected[i]:
            continue
        flags = select(selected[i]) if selected else []
        tasks[f"protocol_{i}.blood"] = ([f"--{mode}", *flags, path], [hashes[i], flags])
    pending = {}
    current = {}
    for name, (argv, inputs) in tasks.items():
        key = digest(encoded([signature, mode, inputs]))
        path = folder / name
        old = previous.get(name, {})
        if path.is_symlink() or (path.exists() and name not in previous):
            raise ValueError(f"unmanaged output {path}")
        if (old.get("key") == key and path.is_file() and
                old.get("sha256") == digest(path.read_bytes())):
            current[name] = old
            continue
        output = run(scanner, *argv, capture=True)
        if mode == "server":
            output = re.sub(rb"^namespace wlgen$", b"namespace wlserver", output, flags=re.M)
        pending[name] = output
        current[name] = {"key": key, "sha256": digest(output)}
    stale = [folder / name for name in previous.keys() - current.keys()]
    for path in stale:
        if path.is_symlink() or (path.exists() and digest(path.read_bytes()) != previous[path.name]["sha256"]):
            raise ValueError(f"refusing to remove modified output {path}")
    if hashes != [digest(p.read_bytes()) for p in files]:
        raise ValueError("XML changed during generation, retry")
    for name, content in pending.items():
        write(folder / name, content)
    for path in stale:
        path.unlink(missing_ok=True)
    write(state, encoded(current))
    if lock and not args.locked:
        write(LOCK, lock)
    print(f"{folder}: {len(pending)} generated, {len(current) - len(pending)} cached, {len(stale)} removed")


def protocols(args):
    if args.interface and not args.files:
        args.files = project()["protocols"]
    if not args.files:
        catalog = installed()
        if MANIFEST.exists():
            for name in project()["protocols"]:
                if name.endswith(".xml"):
                    catalog[name] = Path(name).absolute()
        if args.json:
            print(json.dumps({k: str(v) for k, v in catalog.items()}, sort_keys=True))
        else:
            for name, path in sorted(catalog.items()):
                print(f"{name}  {path}")
        return
    result = run(binary("wl-scan"), "--describe", *select(args.interface),
                 *resolve(args.files), capture=True)
    if args.json:
        sys.stdout.buffer.write(result)
    else:
        for group in json.loads(result):
            for item in group:
                if item["kind"] in ("interface", "event", "request", "enum"):
                    print(item["path"], json.dumps(item["attributes"], ensure_ascii=True))


def validate(args):
    scanner = binary("wl-scan")
    if args.compare:
        if len(args.files) != 2 or args.locked:
            raise ValueError("comparison needs OLD.xml NEW.xml")
        return subprocess.call([scanner, "--compare", *(resolve([f])[0] for f in args.files)])
    if args.files:
        if args.locked:
            raise ValueError("--locked requires project inputs")
        files = resolve(args.files)
        flags = []
    else:
        data = project()
        files = resolve(data["protocols"])
        if args.locked:
            lockfile(data, files, True)
        flags = select(data.get("interfaces", []))
    return subprocess.call([scanner, "--validate", *flags, *files])


def doctor(args):
    checks = {}
    for name, cmd in {
        "blood": ("blood", "--version"), "clang": ("clang", "--version"),
        "pkg-config": ("pkg-config", "--version"),
        **{name: ("pkg-config", "--modversion", name)
           for name in ("wayland-client", "wayland-server", "wayland-protocols")}
    }.items():
        try:
            checks[name] = read(*cmd).splitlines()[0]
        except (OSError, subprocess.CalledProcessError, IndexError):
            checks[name] = None
    if checks["wayland-client"] and checks["wayland-protocols"]:
        try:
            selected = sdk_protocols()
            files = resolve(["core", *selected, LAYER.stem])
            checks["SDK protocol XML"] = f"{len(files)} files"
        except (OSError, ValueError, subprocess.CalledProcessError):
            checks["SDK protocol XML"] = None
    clang = re.search(r"version (\d+)", checks["clang"] or "")
    if clang and int(clang[1]) < 16:
        checks["clang 16+"] = None
    if args.live:
        # Only expose interface names and highest advertised versions here.
        result = subprocess.run([binary("probe"), "inspect"], stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, timeout=8)
        versions = {}
        if not result.returncode:
            for row in json.loads(result.stdout)["globals"]:
                name = row["interface"]
                versions[name] = max(row["version"], versions.get(name, 0))
        checks["registry"] = versions or None
        required = {"wl_compositor": 4, "wl_shm": 1, "xdg_wm_base": 1}
        for name, version in required.items():
            if versions.get(name, 0) < version:
                checks[f"xdg window requires {name} v{version}+"] = None
        checks["fractional scaling"] = ("available" if "wp_viewporter" in versions and
                                         "wp_fractional_scale_manager_v1" in versions else "integer fallback")
    if args.json:
        print(json.dumps(checks, sort_keys=True))
    else:
        for name, value in checks.items():
            print(f"{name}: {value or 'missing'}")
        if TOOLCHAIN not in (checks["blood"] or ""):
            print(f"The workspace pins Blood {TOOLCHAIN}")
    return int(not all(checks.values()))


def live(args):
    tracing = args.command == "trace"
    if tracing and (not 0 <= args.duration <= 60000 or not 1 <= args.limit <= 65536):
        raise ValueError("duration must be 0..60000 ms and limit 1..65536")
    command = [binary("probe"), args.command]
    if tracing:
        command.extend([str(args.duration), str(args.limit)])
    # A compositor can include payloads in libwayland diagnostics. Print none
    # of its stderr, including when it disconnects or rejects the request.
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                            timeout=8 + (args.duration / 1000 if tracing else 0))
    if result.returncode:
        raise ValueError("Wayland probe failed, check the display socket and XDG_RUNTIME_DIR")
    data = json.loads(result.stdout)
    if tracing:
        filters = {"interface": args.interface, "direction": args.direction, "message": args.message,
                   "object_id": args.object, "opcode": args.opcode}
        data["entries"] = [e for e in data["entries"] if
                           all(v is None or e[k] == v for k, v in filters.items())]
    elif args.interface:
        data["globals"] = [g for g in data["globals"] if g["interface"] == args.interface]
        for name in ("outputs", "seats"):
            if args.interface != "wl_" + name[:-1]:
                data[name] = []
    if args.json:
        print(json.dumps(data, sort_keys=True))
    elif tracing:
        for e in data["entries"]:
            print(f"{e['time_ns']} ns {e['direction']} {e['interface']}@{e['object_id']}."
                  f"{e['message']} opcode={e['opcode']} v{e['version']} "
                  f"bytes={e['bytes']} descriptors={e['descriptors']}")
        print(f"dropped={data['dropped']}")
    else:
        for g in data["globals"]:
            print(f"{g['id']} {ascii(g['interface'])} v{g['version']}")
        for group in ("outputs", "seats"):
            for row in data[group]:
                print(group[:-1], json.dumps(row, sort_keys=True))


def benchmark(args):
    if not 1 <= args.runs <= 100:
        raise ValueError("--runs must be 1..100")
    files = resolve(args.files or ["core"])
    scanner = binary("wl-scan")
    samples = []
    for _ in range(args.runs):
        start = time.perf_counter_ns()
        size = sum(len(run(scanner, "--client", f, capture=True)) for f in files)
        samples.append(time.perf_counter_ns() - start)
    print(json.dumps({"mode": "client", "files": len(files), "generated_bytes": size,
                      "elapsed_ns": samples, "median_ns": statistics.median(samples)}))


def main():
    os.environ.pop("BLOOD_DB", None)
    os.environ.pop("WAYLAND_DEBUG", None)
    parser = argparse.ArgumentParser(prog="bwl", description="Blood Wayland SDK tools")
    parser.add_argument("--version", action="version", version=f"blood-wayland {VERSION}")
    parser.add_argument("-C", "--directory", dest="cwd", type=Path, help="run in this directory")
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("init", help="create an editable app and bwl.json")
    p.add_argument("directory", type=Path)
    p.add_argument("-t", "--template", choices=TEMPLATES, default="app")
    p.set_defaults(handler=init)
    for name in ("add", "remove"):
        p = sub.add_parser(name, help=f"{name} a protocol in bwl.json")
        p.add_argument("protocols", nargs="+", metavar="NAME_OR_XML")
        p.set_defaults(handler=update)
    for name in ("protocols", "generate", "validate", "compare", "benchmark"):
        p = sub.add_parser(name, help={
            "protocols": "list protocols or describe XML declarations",
            "generate": "generate incremental bindings", "validate": "check a closed XML set",
            "compare": "check changes from OLD.xml to NEW.xml", "benchmark": "time scanner generation"
        }[name])
        p.add_argument("files", nargs=2 if name == "compare" else "*", metavar="NAME_OR_XML")
        if name in ("generate", "protocols"):
            p.add_argument("--interface", action="append", default=[], help="select a root, repeatable")
        if name == "generate":
            p.add_argument("--out", "-o", type=Path, help="owned output directory")
            modes = p.add_mutually_exclusive_group()
            for mode in ("client", "server", "raw"):
                modes.add_argument("--" + mode, action="store_const", dest="mode", const=mode)
            p.set_defaults(mode="client")
        if name == "benchmark":
            p.add_argument("--runs", type=int, default=5)
        if name == "protocols":
            p.add_argument("--json", action="store_true")
        if name in ("generate", "validate", "compare"):
            p.add_argument("--locked", action="store_true")
        if name == "validate":
            p.add_argument("--compare", action="store_true")
        if name == "compare":
            p.set_defaults(compare=True)
        p.set_defaults(handler={"protocols": protocols, "generate": generate, "validate": validate,
                                "compare": validate, "benchmark": benchmark}[name])
    for name in ("inspect", "trace", "doctor"):
        p = sub.add_parser(name, help={"inspect": "query live globals, seats and outputs",
            "trace": "trace redacted probe traffic", "doctor": "check build tools offline"}[name])
        p.add_argument("--json", action="store_true")
        if name != "doctor":
            p.add_argument("--interface")
        else:
            p.add_argument("--live", action="store_true", help="also check advertised window protocols")
        if name == "trace":
            p.add_argument("--duration", type=int, default=0, metavar="MS")
            p.add_argument("--limit", type=int, default=1024)
            p.add_argument("--direction", choices=("request", "event"))
            p.add_argument("--message")
            p.add_argument("--opcode", type=int)
            p.add_argument("--object", type=int)
        p.set_defaults(handler=doctor if name == "doctor" else live)
    for name in ("build", "test"):
        p = sub.add_parser(name, help=f"{name} the project in a temporary workspace")
        p.add_argument("--locked", action="store_true")
        if name == "build":
            p.add_argument("--release", action="store_true")
        p.set_defaults(handler=build)
    sub.add_parser("version", help="print the SDK version").set_defaults(
        handler=lambda args: print(f"blood-wayland {VERSION}"))
    args = parser.parse_args()
    if args.cwd:
        os.chdir(args.cwd)
    if args.command == "test" and not MANIFEST.exists():
        if args.locked:
            raise ValueError("--locked requires project inputs")
        return subprocess.call(["blood", "test"], cwd=ROOT / "scan")
    return args.handler(args)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.SubprocessError, KeyError) as error:
        sys.exit(f"bwl: {error}")
