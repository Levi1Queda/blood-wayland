"""Run one external XDG/SHM client, with and without its first ACK."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "tools"))
import bwl


def build(work):
    project = work / "consumer"
    bwl.run(ROOT / "bwl", "init", project)
    shutil.copyfile(ROOT / "tests/first_window/main.blood", project / "app/main.blood")
    bwl.run(ROOT / "bwl", "-C", project, "generate")
    bwl.run(ROOT / "bwl", "-C", project, "build", "--locked")
    pixels = bwl.headless_pixels(json.loads((project / "bwl.json").read_text()))
    host = work / "host"
    bwl.run(ROOT / "scripts/sdk.sh", "--server-only", host, "headless",
            env={**os.environ, "SDK_EXAMPLE_DIR": str(ROOT / "tools")})
    bwl.run("blood", "build", "bwl_headless.main", "--dev", "-o", work / "compositor", cwd=host)
    return project / "build/app", pixels


def diagnose(lines, result):
    trace = []
    status = None
    for line in lines:
        step, _, detail = line.partition(" ")
        if step == "protocol_error":
            interface, obj, code = detail.split(" ")
            result["protocol_error"] = {"interface": interface, "id": int(obj), "code": int(code)}
            if interface == "xdg_surface" and code == "3":
                result["protocol_error"]["name"] = "unconfigured_buffer"
            status = step
        elif step in ("disconnect", "timeout", "client_error"):
            status = step
            if detail:
                result["message"] = detail
        else:
            trace.append(line)
    result["trace"] = trace
    result["last_stage"] = trace[-1].split()[0] if trace else None
    exit_code = result["app_exit"]
    if result.get("timed_out") or exit_code == 124:
        status = "timeout"
    elif exit_code < 0 or exit_code >= 128 or result.get("compositor_exit", 0) < 0:
        status = "crash"
    elif exit_code == 125:
        status = "runner_error"
    elif exit_code == 0 and status is None:
        status = "complete" if result["last_stage"] == "frame.done" else "incomplete"
    result["status"] = status or "client_error"


def matches(result):
    trace = result["trace"]
    if len(trace) < 2 or trace[0] != "commit.empty":
        return False
    configure = re.fullmatch(r"configure (\d+) xdg_surface#(\d+)", trace[1])
    if not configure:
        return False
    serial, obj = configure.groups()
    private = result["server"] == "private"
    if result["case"] == "valid":
        return (trace[2:] == [f"ack_configure {serial}", "attach", "commit.buffer", "frame.done"]
                and result["status"] == "complete" and (not private or result.get("smoke_ok")))
    if trace[2:] != ["attach", "commit.buffer"] or result["app_exit"] != 1:
        return False
    if private:
        return (result["stage"] == "first_frame" and "frame" not in result
                and result["compositor_exit"] == 1 and result["status"] == "disconnect")
    error = result.get("protocol_error", {})
    return (result["status"] == "protocol_error" and error.get("id") == int(obj)
            and error.get("interface") == "xdg_surface" and error.get("code") == 3)


def probe(work, app, pixels, server, case):
    args = ["--omit-ack"] if case == "omit-ack" else []
    result = {"server": server, "case": case}
    if server == "private":
        stage = work / case
        stage.mkdir()
        with (stage / "client.log").open("w+") as log:
            try:
                bwl.verify_window(app, work / "compositor", stage, pixels, result,
                                  client_args=args, client_stdout=log)
            except ValueError as error:
                result.update(smoke_ok=False, message=str(error))
            else:
                result.update(smoke_ok=True, stage="complete")
            log.seek(0)
            lines = log.read().splitlines()
    else:
        run = subprocess.run([ROOT / "tests/weston.sh", "--run", app, *args],
                             stdout=subprocess.PIPE, text=True)
        result["app_exit"] = run.returncode
        lines = run.stdout.splitlines()
    diagnose(lines, result)
    result["matched"] = matches(result)
    return result


def summary(row):
    detail = row["status"]
    if "protocol_error" in row:
        error = row["protocol_error"]
        detail += " {interface}#{id} code={code}".format(**error) + " " + error.get("name", "")
    if "frame" in row:
        detail += " pixels " + " ".join(str(p["actual"]) for p in row["frame"]["pixels"])
    verdict = "PASS" if row["matched"] else "FAIL"
    print(f"{verdict} {row['server']:7} {row['case']:8} {' -> '.join(row['trace'])} | {detail}")
    if not row["matched"] and "message" in row:
        print(row["message"])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="emit the full CI report")
    args = parser.parse_args()
    os.environ.pop("BLOOD_DB", None)
    versions = {"sdk": bwl.VERSION, "weston": bwl.read("weston", "--version"), **bwl.offline_checks()}
    if not all(versions.values()):
        sys.exit("Missing prerequisites. Run ./bwl doctor --json")
    os.environ["WL_SCAN"] = str(bwl.binary("wl-scan"))
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        app, pixels = build(work)
        runs = [probe(work, app, pixels, server, case)
                for case in ("valid", "omit-ack") for server in ("private", "weston")]
        ok = all(row["matched"] for row in runs)
        if args.json:
            print(json.dumps({"ok": ok, "versions": versions, "runs": runs}, indent=2))
        else:
            for row in runs:
                summary(row)
        return int(not ok)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
