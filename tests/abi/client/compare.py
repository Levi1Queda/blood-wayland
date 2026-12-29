"""A private wire peer. Check both request streams before comparing callbacks."""
import difflib
import hashlib
import mmap
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import tempfile


def word(value):
    return struct.pack("<I", value)


def string(value):
    raw = value.encode() + b"\0"
    return word(len(raw)) + raw.ljust((len(raw) + 3) & ~3, b"\0")


def frame(target, opcode, body):
    return struct.pack("<IHH", target, opcode, len(body) + 8) + body


def read(sock, size):
    data = bytearray()
    while len(data) < size:
        block = sock.recv(size - len(data))
        if not block:
            raise RuntimeError("unexpected client EOF")
        data.extend(block)
    return bytes(data)


def constructor(sock, target, opcode, args=b""):
    expected = frame(target, opcode, args + word(0))[:-4]
    actual = read(sock, len(expected))
    if actual != expected:
        raise RuntimeError(f"request {actual.hex()} != {expected.hex()}")
    obj, = struct.unpack("<I", read(sock, 4))
    if not 1 < obj < 0xff000000 or obj == target:
        raise RuntimeError(f"invalid new_id {obj}")
    return obj


def done(callback):
    return frame(callback, 0, word(123))


def expect(sock, target, opcode, body=b""):
    expected = frame(target, opcode, body)
    actual = read(sock, len(expected))
    if actual != expected:
        raise RuntimeError(f"request {actual.hex()} != {expected.hex()}")


def present(sock, registry, compositor, shm, name):
    # The preceding sync separates the FD-bearing batch from earlier binds.
    packet, fds, flags, _ = socket.recv_fds(sock, 16, 1, socket.MSG_CMSG_CLOEXEC)
    try:
        if len(fds) != 1 or flags & socket.MSG_CTRUNC:
            raise RuntimeError("expected one SHM pool descriptor")
        packet += read(sock, 16 - len(packet))
        pool = struct.unpack_from("<I", packet, 8)[0]
        if packet != frame(shm, 0, word(pool) + word(16)) or os.fstat(fds[0]).st_size != 16:
            raise RuntimeError("invalid SHM pool")
        pixels = mmap.mmap(fds[0], 16, access=mmap.ACCESS_READ)
    finally:
        for fd in fds:
            os.close(fd)
    with pixels:
        body = read(sock, 32)
        buffer = struct.unpack_from("<I", body, 8)[0]
        if body != frame(pool, 0, struct.pack("<6I", buffer, 0, 2, 2, 8, 1)):
            raise RuntimeError("invalid XRGB8888 buffer")
        expect(sock, pool, 1)
        surface = constructor(sock, compositor, 0)
        region = constructor(sock, compositor, 1)
        expect(sock, region, 1, struct.pack("<4i", -1, 0, 3, 2))
        expect(sock, region, 2, struct.pack("<4i", -1, 0, 1, 2))
        expect(sock, surface, 4, word(region))
        expect(sock, surface, 5, word(0))
        expect(sock, region, 0)
        expect(sock, surface, 7, word(0))
        expect(sock, surface, 8, word(1))
        for step in range(3):
            cb = constructor(sock, surface, 3)
            expect(sock, surface, 1, struct.pack("<3I", buffer, 0, 0))
            size = 1 if step else 2
            op = 9 if step == 1 and (name - 23) % 2 == 0 else 2
            expect(sock, surface, op, struct.pack("<4I", 0, 0, size, size))
            expect(sock, surface, 6)
            callback = constructor(sock, 1, 0)
            ids = [registry, compositor, shm, buffer, surface, cb, callback]
            if not step:
                ids.extend([pool, region])
            if len(set(ids)) != len(ids) or min(ids) < 2 or max(ids) >= 0xff000000:
                raise RuntimeError("invalid or duplicate object ID")
            expected = b"".join(word((0xff000000 | name << 8 | i) + (0 if i else step * 16))
                                for i in range(4))
            if pixels[:] != expected:
                raise RuntimeError(f"SHM pixels {pixels[:].hex()} != {expected.hex()}")
            retired = b"" if step else frame(1, 1, word(pool)) + frame(1, 1, word(region))
            release = frame(buffer, 0, b"")
            sequence = (done(cb) + release) if step == 1 else (release + done(cb))
            sock.sendall(retired + sequence + frame(1, 1, word(cb)) + done(callback))
    expect(sock, surface, 1, bytes(12))
    expect(sock, surface, 6)
    expect(sock, buffer, 0)
    expect(sock, surface, 0)
    final = constructor(sock, 1, 0)
    sock.sendall(frame(1, 1, word(buffer)) + frame(1, 1, word(surface)) +
                 frame(registry, 1, word(8)) + done(final))


def serve(sock, index, with_shm):
    registry = constructor(sock, 1, 1)
    sync = constructor(sock, 1, 0)
    if sync == registry:
        raise RuntimeError("callback reused a live registry ID")
    name, version = 23 + index, (6 if index % 2 == 0 else 3)
    events = (frame(registry, 0, word(8) + string("wl_shm") + word(1)) +
              frame(registry, 0, word(name) + string("wl_compositor") + word(version)) +
              done(sync) + frame(1, 1, word(sync)))
    sock.sendall(events[:5])
    sock.sendall(events[5:])
    bind = word(name) + string("wl_compositor") + word(min(version, 4))
    compositor = constructor(sock, registry, 0, bind)
    shm = constructor(sock, registry, 0, word(8) + string("wl_shm") + word(1)) if with_shm else None
    sync = constructor(sock, 1, 0)
    if sync in (registry, compositor, shm):
        raise RuntimeError("callback reused a live proxy ID")
    # Delay the final delete_id past disconnect. A receiver may return
    # immediately on done and close with unread bytes, causing ECONNRESET.
    if with_shm:
        sock.sendall(frame(shm, 0, word(0)) + frame(shm, 0, word(1)) + done(sync))
        present(sock, registry, compositor, shm, name)
    else:
        sock.sendall(frame(registry, 1, word(8)) + done(sync))
    if sock.recv(1):
        raise RuntimeError("unexpected request during local proxy destruction")


def run(binary, library, count, directory):
    path = directory / "display"
    env = dict(os.environ, XDG_RUNTIME_DIR=str(directory), WAYLAND_DISPLAY=path.name)
    env["LD_LIBRARY_PATH"] = str(library.parent)
    digest = hashlib.sha256(binary.read_bytes()).hexdigest()
    with socket.socket(socket.AF_UNIX) as server, tempfile.TemporaryFile() as out:
        server.bind(str(path))
        server.listen()
        server.settimeout(5)
        with subprocess.Popen([binary, path, str(count)], env=env, stdout=out) as process:
            try:
                for index in range(count):
                    with server.accept()[0] as client:
                        client.settimeout(5)
                        serve(client, index, False)
                    with server.accept()[0] as client:
                        client.settimeout(5)
                        serve(client, index, True)
                    with server.accept()[0] as client:
                        client.settimeout(5)
                        constructor(client, 1, 0)  # EOF during roundtrip
                if process.wait(timeout=5):
                    raise RuntimeError(f"consumer exited {process.returncode}")
            finally:
                if process.poll() is None:
                    process.kill()
                path.unlink()
        out.seek(0)
        header, *trace = out.read().decode().splitlines(keepends=True)
    loaded = Path(header.removeprefix("library ").rstrip()).resolve(strict=True)
    if not loaded.samefile(library):
        raise RuntimeError(f"expected {library}, loaded {loaded}")
    print(f"library={loaded} consumer_sha256={digest} {trace[-1].strip()}")
    return digest, trace


if __name__ == "__main__":
    binary, reference, blood = map(Path, sys.argv[1:4])
    if reference.samefile(blood):
        sys.exit("expected two distinct libraries")
    count = int(sys.argv[4])
    digest, expected = run(binary, reference, count, binary.parent)
    other, actual = run(binary, blood, count, binary.parent)
    if digest != other:
        sys.exit("consumer changed between runs")
    if expected != actual:
        sys.stderr.writelines(difflib.unified_diff(expected, actual, "reference", "Blood"))
        sys.exit(1)
    for line in actual:
        print(line, end="")
        if line.startswith("closed "):
            break
    print(f"client ABI: {count} matching cycles, {3 * count} SHM frames and {count} peer closures per library")
