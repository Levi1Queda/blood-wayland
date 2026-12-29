"""Independent Wayland wire peer for the private broker test display."""
import array
import os
from pathlib import Path
import signal
import socket
import struct
import subprocess
import time


MANAGER = "wp_security_context_manager_v1"
OUTPUT = "wl_output"


def word(n):
    return struct.pack("<I", n)


def string(s):
    data = s.encode() + b"\0"
    return word(len(data)) + data + bytes(-len(data) % 4)


def message(obj, opcode, payload=b""):
    return struct.pack("<IHH", obj, opcode, len(payload) + 8) + payload


def receive(sock):
    header = sock.recv(8, socket.MSG_WAITALL)
    if not header:
        raise EOFError
    obj, op, size = struct.unpack("<IHH", header)
    assert size >= 8 and size % 4 == 0
    return obj, op, sock.recv(size - 8, socket.MSG_WAITALL)


def connect(path):
    sock = socket.socket(socket.AF_UNIX)
    sock.settimeout(2)
    sock.connect(path)
    sock.sendall(message(1, 1, word(2)))  # get_registry
    return sock


def registry(sock, expected):
    while True:
        obj, op, data = receive(sock)
        if obj == 2 and op == 0:
            name, length = struct.unpack_from("<II", data)
            assert data[8:8 + length] == expected.encode() + b"\0", data
            return name


def sync(sock, serial=5):
    sock.sendall(message(1, 0, word(serial)))
    while True:
        obj, op, data = receive(sock)
        if obj == serial:
            return
        # No unexpected manager advertisement, even after registry creation.
        assert (obj, op) == (1, 1), (obj, op, data)


def issuer():
    sock = connect("broker")
    name = registry(sock, MANAGER)
    sock.sendall(message(2, 0, word(name) + string(MANAGER) + word(1) + word(3)))
    return sock


def create(sock, path, obj=4, mode="valid"):
    read, write = os.pipe()
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(path)
        if mode != "bound":
            listener.listen()
        listener.setblocking(mode == "blocking")
        data = message(3, 1, word(obj))
        rights = array.array("i", [listener.fileno(), read])
        assert sock.sendmsg([data], [(socket.SOL_SOCKET, socket.SCM_RIGHTS, rights)]) == len(data)
    os.close(read)
    return write


def metadata():
    return b"".join(message(4, op, string(value)) for op, value in
                    enumerate(("org.test", "app", "instance"), 1))


def error(sock, target, code):
    obj, op, data = receive(sock)
    assert (obj, op) == (1, 0) and data[:8] == word(target) + word(code), data


def dropped(sock):
    try:
        assert sock.recv(1) == b""
    except ConnectionResetError:
        pass


def retired(path):
    deadline = time.monotonic() + 2
    while True:
        with socket.socket(socket.AF_UNIX) as probe:
            probe.settimeout(0.5)
            try:
                probe.connect(path)
            except ConnectionRefusedError:
                return
        assert time.monotonic() < deadline
        time.sleep(0.01)


def exercise(events):
    for mode in ("bound", "blocking"):
        with issuer() as sock:
            end = create(sock, mode, mode=mode)
            error(sock, 3, 1)
            os.close(end)

    for path, requests, code in [
        ("duplicate", metadata() + message(4, 2, string("again")), 2),
        ("long", message(4, 1, string("a" * 33)), 3),
        ("used", metadata() + message(4, 4) + message(4, 4), 1),
    ]:
        with issuer() as sock:
            end = create(sock, path)
            sock.sendall(requests)
            error(sock, 4, code)
            os.close(end)
            retired(path)

    with issuer() as sock:
        end = create(sock, "cancel")
        sock.sendall(message(4, 0))
        sync(sock)
        retired("cancel")
        os.close(end)

    with issuer() as sock:
        ends = [create(sock, f"limit{i}", i + 4) for i in range(3)]
        dropped(sock)
        for i, end in enumerate(ends):
            retired(f"limit{i}")
            os.close(end)

    with issuer() as sock:
        end = create(sock, "early")
        os.close(end)
        sock.sendall(metadata() + message(4, 4))
        sync(sock)
        retired("early")

    with issuer() as sock:
        end = create(sock, "live")
        sock.sendall(metadata() + message(3, 0))
        sync(sock)
        with connect("live") as queued:
            queued.settimeout(0.05)
            try:
                queued.recv(1)
                raise AssertionError("accepted before commit")
            except TimeoutError:
                pass
            queued.settimeout(2)
            sock.sendall(message(4, 4) + message(4, 0))
            registry(queued, OUTPUT)
            sync(queued, 3)
            with connect("live") as extra:
                dropped(extra)

    # Creator and first restricted client are both gone. Ordinary pipe data
    # must not revoke the listener. Closing the writer must revoke it.
    # A local close can race the next accept on a one-peer broker.
    assert events.readline() == b"peer released\n"
    os.write(end, b"x")
    with connect("live") as peer:
        registry(peer, OUTPUT)
        sync(peer, 3)
        os.close(end)
        retired("live")
        sync(peer, 4)


with subprocess.Popen(["../check"], stdout=subprocess.PIPE) as server:
    try:
        assert server.stdout.readline() == b"ready\n"
        fds = Path(f"/proc/{server.pid}/fd")
        with issuer() as sock:
            sync(sock, 4)
            baseline = len(list(fds.iterdir()))
            exercise(server.stdout)
            sync(sock, 5)
            deadline = time.monotonic() + 2
            while len(list(fds.iterdir())) != baseline:
                assert time.monotonic() < deadline, "server leaked descriptors"
                time.sleep(0.01)
        server.send_signal(signal.SIGUSR1)
        assert server.wait(timeout=3) == 0
    finally:
        if server.poll() is None:
            server.kill()
print("wlext: validation, metadata, limits, scoped globals, hangup and fd cleanup passed")
