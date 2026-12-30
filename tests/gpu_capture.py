"""Validate the private Cage output independently of the rendering client."""
import os
from pathlib import Path
import re
import subprocess
import sys


def check_frame(client, index):
    raw = subprocess.check_output(["grim", "-t", "ppm", "-"], timeout=3)
    magic, dimensions, maximum, pixels = raw.split(b"\n", 3)
    width, height = map(int, dimensions.split())
    if magic != b"P6" or maximum != b"255" or min(width, height) < 2:
        raise ValueError("Invalid output capture")
    blue = 32 + 96 * index
    split = height if client == "vulkan" else height // 2
    expected = (bytes([240, 0, blue]) * (width * split) +
                bytes([0, 240, blue]) * (width * (height - split)))
    if pixels != expected:
        raise ValueError(f"Wrong {client} output at frame {index + 1}")
    print(f"{client} frame {index + 1}: {width}x{height} RGB verified")


def check_trace(client, trace):
    renderer = "Vulkan GPU: " if client == "vulkan" else "GLES "
    device = next((line for line in trace.splitlines() if line.startswith(renderer)), "")
    if not device or re.search("llvmpipe|softpipe|swrast|swiftshader", device, re.I):
        raise ValueError(f"Expected a hardware renderer, got {device!r}")
    print(device)
    if client == "vulkan":
        destinations = re.findall(r"wp_viewport[#@]\d+\.set_destination\((\d+), (\d+)\)", trace)
        if not destinations or len(set(destinations)) != 1:
            raise ValueError("Expected a fixed viewport destination")
        width, height = map(int, destinations[0])
        expected = [f"{(width*s+60)//120}x{(height*s+60)//120}" for s in (150, 180, 120)]
        if re.findall(r"^swapchain (\d+x\d+)$", trace, re.M) != expected:
            raise ValueError(f"Expected swapchain extents {expected}")
        print(f"viewport {width}x{height}, swapchains {', '.join(expected)}")
    # Match attached IDs to linux-dmabuf imports, including asynchronous created events.
    imported = set(re.findall(
        r"zwp_linux_buffer_params_v1[#@]\d+\.(?:created|create_immed)\(new id wl_buffer[#@](\d+)", trace
    ))
    attached = re.findall(r"wl_surface[#@]\d+\.attach\(wl_buffer[#@](\d+)", trace)
    if len(attached) != 3 or not imported.issuperset(attached) or ".create_pool(" in trace:
        raise ValueError("Expected three DMA-BUF attachments without SHM")


def main(root, client):
    socket = Path(os.environ["WAYLAND_DISPLAY"])
    if (socket.is_absolute() or len(socket.parts) != 1 or
            Path(os.environ["XDG_RUNTIME_DIR"]) != root or not (root / socket).is_socket()):
        raise ValueError("Expected a private Cage socket")
    args = [root / client, "--gpu" if client == "vulkan" else "--capture"]
    env = dict(os.environ, WAYLAND_DEBUG="client", LD_LIBRARY_PATH=str(root))
    log = root / "client.log"
    with log.open("w") as output, subprocess.Popen(
        args, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=output
    ) as proc:
        try:
            for index in range(3):
                if proc.stdout.readline() != f"frame {index + 1}\n".encode():
                    raise ValueError("Missing frame callback")
                check_frame(client, index)
                proc.stdin.write(b"ok\n")
                proc.stdin.flush()
            if proc.wait(timeout=3):
                raise ValueError("GPU client failed on shutdown")
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
    check_trace(client, log.read_text())
    print(f"{client} verified")


if __name__ == "__main__":
    main(Path(sys.argv[1]), sys.argv[2])
