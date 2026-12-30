"""Observe one disposable XDG/SHM client on a Wayland display, then stop it."""
import argparse
import json
import os
import select
import socket
import struct
import subprocess
import sys
import tempfile
import time


def word(data, index=0):
    return struct.unpack_from("=I", data, 4 * index)[0]


class FirstWindow:
    """Only follow the first get_toplevel, not cursors, decorations or sync callbacks."""

    def __init__(self):
        self.objects = {1: "wl_display"}
        self.roles = {}
        self.buffers = {}
        self.surface = self.role = self.top = None
        self.serials = {}
        self.configured = self.geometry = None
        self.ack = None
        self.pending = None
        self.frames = set()
        self.committed = False
        self.closed = False
        self.done = False
        self.trace = []
        self.result = {"format": 1, "trace": self.trace}

    def record(self, stage, **fields):
        if len(self.trace) >= 256:
            raise ValueError("trace limit exceeded")
        self.trace.append({"stage": stage, **fields})

    def request(self, obj, op, data):
        # Stable opcodes from wayland.xml and stable/xdg-shell/xdg-shell.xml.
        kind = self.objects.get(obj)
        if kind == "wl_display" and op == 1:  # get_registry
            self.objects[word(data)] = "wl_registry"
        elif kind == "wl_registry" and op == 0:  # bind(name, interface, version, id)
            size = word(data, 1)
            name = data[8:8+size-1]
            if name in (b"wl_compositor", b"wl_shm", b"xdg_wm_base"):
                self.objects[word(data, -1)] = name.decode("ascii")
        elif kind == "wl_compositor" and op == 0:
            self.objects[word(data)] = "wl_surface"
        elif kind == "wl_shm" and op == 0:
            self.objects[word(data)] = "wl_shm_pool"
        elif kind == "wl_shm_pool" and op == 0:  # create_buffer
            self.buffers[word(data)] = (word(data, 2), word(data, 3))
        elif kind == "xdg_wm_base" and op == 2:
            self.objects[word(data)] = "xdg_surface"
            self.roles[word(data)] = word(data, 1)
        elif kind == "xdg_surface" and op == 1 and self.role is None:
            self.role, self.surface = obj, self.roles[obj]
            self.top = word(data)
            self.objects[self.top] = "xdg_toplevel"
            self.record("toplevel", xdg_surface=obj, surface=self.surface)
        elif not self.committed and obj == self.top and op == 8:
            self.record("set_min_size", width=word(data), height=word(data, 1))
        elif not self.committed and obj == self.role and op == 3:
            self.geometry = (word(data, 2), word(data, 3))
            self.record("set_window_geometry", width=self.geometry[0], height=self.geometry[1])
        elif not self.committed and obj == self.role and op == 4:
            self.ack = word(data)
            self.record("ack_configure", serial=self.ack)
            if self.ack not in self.serials:
                self.result["finding"] = "unknown_configure_serial"
        elif not self.committed and obj == self.surface and kind == "wl_surface":
            if op == 1:  # attach can replace a pending buffer or detach it
                buf = word(data)
                self.pending = (buf, self.buffers.get(buf)) if buf else None
                self.record("attach", buffer=buf)
            elif op == 3:
                self.frames.add(word(data))
                self.record("frame.request", callback=word(data))
            elif op == 6:
                self.commit()

    def commit(self):
        if self.pending is None:
            self.record("commit.empty")
            self.frames.clear()
            return
        self.committed = True
        buf, size = self.pending
        self.record("commit.buffer", buffer=buf)
        if size:
            self.result["shm"] = {"width": size[0], "height": size[1]}
        if not self.serials:
            self.result["finding"] = "commit_before_configure"
        elif self.ack is None:
            self.result["finding"] = "missing_ack_configure"
        elif self.exceeds_fullscreen():
            self.result["finding"] = "geometry_exceeds_fullscreen"
        elif not size:
            self.result["finding"] = "unsupported_buffer"
        elif not self.frames:
            self.result["finding"] = "no_frame_request"

    def exceeds_fullscreen(self):
        # Compare logical geometry to the acknowledged configure. SHM dimensions
        # are in buffer pixels and can differ due to scaling and decorations.
        config = self.serials.get(self.ack)
        if not config or not config["fullscreen"] or not self.geometry:
            return False
        return any(0 < config[axis] < value for axis, value in zip(("width", "height"), self.geometry))

    def event(self, obj, op, data):
        if obj == 1 and op == 0:  # wl_display.error, omit the server's free-form text
            target, code = word(data), word(data, 1)
            kind = self.objects.get(target)
            error = {"interface": kind, "id": target, "code": code}
            if kind == "xdg_surface" and code == 3:
                error["name"] = "unconfigured_buffer"
            elif kind == "xdg_wm_base" and code == 4:
                error["name"] = "invalid_surface_state"
            self.result["protocol_error"] = error
        elif obj == 1 and op == 1:  # delete_id permits reuse
            old = word(data)
            if old in (self.surface, self.role, self.top):
                self.closed = True
            self.objects.pop(old, None)
            self.buffers.pop(old, None)
            self.roles.pop(old, None)
            self.frames.discard(old)
        elif self.objects.get(obj) == "wl_registry" and op == 0:
            name = data[8:8+word(data, 1)-1]
            if "globals" not in self.result:
                self.result["globals"] = {}
                self.record("registry")
            if name in (b"wl_compositor", b"wl_shm", b"xdg_wm_base", b"wl_seat"):
                self.result["globals"][name.decode("ascii")] = word(data, -1)
        elif obj == self.top and op == 0 and not self.committed:
            states = struct.iter_unpack("=I", data[12:12+word(data, 2)])
            self.configured = dict(width=word(data), height=word(data, 1), fullscreen=(2,) in states)
        elif obj == self.role and op == 0 and not self.committed:
            self.serials[word(data)] = self.configured
            self.record("configure", serial=word(data), **(self.configured or {}))
        elif self.committed and obj in self.frames and op == 0:
            self.done = True
            self.record("frame.done", callback=obj)


class Stream:
    """Wayland messages can straddle recvmsg calls, independently in each direction."""

    def __init__(self, observe):
        self.observe = observe
        self.pending = bytearray()

    def feed(self, chunk):
        self.pending.extend(chunk)
        offset = 0
        while len(self.pending) - offset >= 8:
            obj, header = struct.unpack_from("=II", self.pending, offset)
            size = header >> 16
            if not obj or size < 8 or size % 4:
                raise ValueError("invalid Wayland header")
            if offset + size > len(self.pending):
                break
            self.observe(obj, header & 65535, self.pending[offset+8:offset+size])
            offset += size
        del self.pending[:offset]


def forward(src, dest, stream, deadline):
    # SCM_RIGHTS descriptors have their own ordering. Pass them exactly once,
    # even on a short write. Never map a client's SHM or read a keymap.
    chunk, fds, flags, _ = socket.recv_fds(src, 65536, 253)
    try:
        if flags & socket.MSG_CTRUNC:
            raise ValueError("truncated descriptor list")
        if not chunk:
            return False
        stream.feed(chunk)
        dest.settimeout(max(0.001, deadline - time.monotonic()))
        sent = socket.send_fds(dest, [chunk], fds) if fds else 0
        if sent < len(chunk):
            dest.sendall(chunk[sent:])
        return True
    finally:
        for fd in fds:
            os.close(fd)


def relay(client, server, window, deadline):
    streams = {client: (server, Stream(window.request)), server: (client, Stream(window.event))}
    while time.monotonic() < deadline:
        ready, _, _ = select.select([server, client], [], [], max(0, deadline-time.monotonic()))
        for src in ready:
            dest, stream = streams[src]
            if not forward(src, dest, stream, deadline):
                return "disconnect" if src == server else "client_closed"
            if "protocol_error" in window.result:
                return "protocol_error"
            if window.done:
                return "complete" if "finding" not in window.result else "invalid_sequence"
            if window.closed:
                return "window_closed"
    return "timeout"


def observe(command, timeout, window):
    path = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
    if not os.path.isabs(path):
        if not os.environ.get("XDG_RUNTIME_DIR"):
            raise ValueError("no XDG_RUNTIME_DIR, select a display or use --headless")
        path = os.path.join(os.environ["XDG_RUNTIME_DIR"], path)
    client, child = socket.socketpair()
    with client, child, socket.socket(socket.AF_UNIX) as server:
        server.settimeout(timeout)
        server.connect(path)
        env = {**os.environ, "WAYLAND_SOCKET": str(child.fileno())}
        env.pop("WAYLAND_DEBUG", None)
        process = subprocess.Popen(command, env=env, pass_fds=(child.fileno(),),
                                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        child.close()
        try:
            try:
                status = relay(client, server, window, time.monotonic()+timeout)
            except TimeoutError:
                status = "timeout"
            except (ConnectionResetError, BrokenPipeError):
                status = "disconnect"
            if "protocol_error" in window.result:
                status = "protocol_error"
            try:
                code = process.wait(timeout=0.1)
                window.result["app_exit"] = code
                if status not in ("protocol_error", "timeout"):
                    if code < 0:
                        status = "crash"
                    elif code != 0 and status != "disconnect":
                        status = "client_error"
            except subprocess.TimeoutExpired:
                pass
            return status
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=0.5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()


def headless(command, timeout):
    with tempfile.TemporaryDirectory() as runtime:
        env = dict(os.environ, XDG_RUNTIME_DIR=runtime, WLR_BACKENDS="headless",
                   WLR_HEADLESS_OUTPUTS="1", WLR_RENDERER="pixman", WLR_LIBINPUT_NO_DEVICES="1")
        for name in ("DISPLAY", "WAYLAND_DISPLAY", "WAYLAND_SOCKET", "WAYLAND_DEBUG", "DBUS_SESSION_BUS_ADDRESS"):
            env.pop(name, None)
        child = subprocess.run(["cage", "--", sys.executable, "-I", os.path.abspath(__file__),
                                "--json", "--timeout", str(timeout), "--", *command],
                               env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=timeout+5)
        if not child.stdout:
            raise ValueError("Cage did not start the isolated diagnostic")
        return json.loads(child.stdout)


def run(args):
    command = args.client
    if command[:1] == ["--"]:
        command = command[1:]
    window = FirstWindow()
    result = window.result
    try:
        if not command or not 0 < args.timeout <= 60:
            raise ValueError("expected a command and timeout in (0, 60] seconds")
        if args.headless:
            result = headless(command, args.timeout)
        else:
            status = observe(command, args.timeout, window)
            result.update(status=status, ok=status == "complete")
    except subprocess.TimeoutExpired:
        result.update(status="timeout", ok=False, message="headless runner deadline exceeded")
    except (OSError, ValueError, struct.error) as error:
        result.update(status="runner_error", ok=False, message=str(error))
    result["last_stage"] = result["trace"][-1]["stage"] if result["trace"] else None
    if args.json:
        print(json.dumps(result))
    else:
        for row in result["trace"]:
            print(row["stage"], *(f"{k}={v}" for k, v in row.items() if k != "stage"))
        if result["last_stage"] == "registry":
            print("Observed globals:", ", ".join(result["globals"]))
        print(" ".join(filter(None, (result["status"], result.get("finding"), result.get("message")))))
        if "protocol_error" in result:
            error = result["protocol_error"]
            print("{interface}#{id} code={code}".format(**error), error.get("name", ""))
        if result.get("finding") == "missing_ack_configure":
            print("Send xdg_surface.ack_configure with the configure serial before the buffer commit.")
        if result.get("finding") == "geometry_exceeds_fullscreen":
            print("Check minimum size and constrain window geometry to the acknowledged fullscreen size.")
    return int(not result["ok"])


def configure(parser):
    parser.add_argument("--json", action="store_true", help="emit a machine-readable report")
    parser.add_argument("--headless", action="store_true", help="use private headless Cage instead of the selected display")
    parser.add_argument("--timeout", type=float, default=5, help="first frame deadline in seconds (default 5)")
    parser.add_argument("client", nargs=argparse.REMAINDER, help="-- COMMAND [ARGS...] (stopped after the probe)")
    parser.set_defaults(handler=run)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    configure(parser)
    sys.exit(run(parser.parse_args()))
