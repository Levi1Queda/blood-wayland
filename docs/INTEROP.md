# 0.1.8 peer revisions

The `--v018` option pins the default-branch tips checked on 2026-12-30.

- [ribelo/bwl c2fad92](https://github.com/ribelo/bwl/commit/c2fad922707dc11ca03b377faafd6f76bd6e63de)
- [libwayland-blood fdc522f](https://github.com/spinualexandru/libwayland-blood/commit/fdc522fb6d24823b3c74a92adf1cef1a8f31d4e0)
- [Bloodland accc40d](https://tangled.org/rockorager.dev/bloodland/tree/accc40dd81067bc0e2747779275d8f215b69b584)

The [echo comparison](PERFORMANCE.md) passed all 36 pairings with
Blood 0.0.28. Both directions of the window test passed. The native
client submitted 401 × 226 and 482 × 272 while the bwl client submitted
321 × 181 at both scales on the same private compositor. Both closed
after the final 640 × 360 frame.

`ABI_PORT="$PEERS/port" tests/interop.sh --v018 "$PEERS/bwl"` passed all six
shared-library window pairings. The port targets Blood 0.0.27. Only the
temporary copy uses a 0.0.28 XML lock, the matching workspace pin and
the position-independent build flags used by the earlier ABI test.
The archived `--current` and `--v015` options keep their existing pins.

# First-window pilot for 0.1.8

[See why GNOME Calculator failed to open](DIAGNOSE.md) on a small
fullscreen output. This second pilot uses unmodified Fedora binaries.

[Reproduce a missing XDG acknowledgment](FIRST-WINDOW.md) with one
external Blood application on the SDK compositor and Weston. Compare
the last client operation, protocol error and private pixel checks.

# Interoperability in 0.1.6

The [six-way study](PERFORMANCE.md) pins
[ribelo/bwl](https://github.com/ribelo/bwl/tree/335d45f87b1c9036a18ca0253fdb9b46f4ddc1f4),
[libwayland-blood](https://github.com/spinualexandru/libwayland-blood/tree/3237cc9efb23bb764a33bb207dd05bc254a979a6)
and [Bloodland](https://tangled.org/rockorager.dev/bloodland/tree/accc40dd81067bc0e2747779275d8f215b69b584).
The default still checks bwl at `61fefe7`. Select `--current` for the 0.1.6
pins above. Select `--v015` with Blood 0.0.23 for the archived 0.1.5 pair,
[bwl aa7d38f](https://github.com/ribelo/bwl/tree/aa7d38f68448aaf0fcc33115183c6bf0edb7e929)
and [libwayland-blood 62082a1](https://github.com/spinualexandru/libwayland-blood/tree/62082a193da23414ef19616a7362713cb2c8ba13).
These are fixed revisions. Neither option tracks a moving branch.

## Native client scaling

Run `examples/headless-scale.sh --release` from the SDK checkout. The
[client](../examples/scale_client/main.blood) opens a native XDG window.
The [headless compositor](../examples/scale_host/main.blood) records
the submitted buffer size, checks two markers in the committed SHM
snapshot, renders the scene, checks the markers again and completes the
frame. Only commits with a frame callback count. Repositioning a window
can cause a separate repaint without new client content.

`tests/interop.sh --current --fetch` also runs
[the bwl client adapter](../tests/interop/scale.blood) against the same
host executable. Each client uses its public size API and draws the
same markers. The server checks pixels and logical extents identically.
The runner checks the recorded buffer sizes separately.

| Preferred scale | Logical size | NativeWindow | bwl WaylandWindow 335d45f |
| --- | --- | --- | --- |
| 125%, frames 1 and 2 | 321 × 181 | 401 × 226 | 321 × 181 |
| 150%, frames 3 and 4 | 321 × 181 | 482 × 272 | 321 × 181 |
| 100%, frame 5 | 640 × 360 | 640 × 360 | 640 × 360 |

[Both runs completed](perf/0.1.6/windows.log). The difference measures
client buffer negotiation on this software compositor. It says nothing
about the bwl compositor's own scaling support or perceived image quality.

## Shared library compatibility

Run `ABI_PORT=/path/to/libwayland-blood tests/interop.sh --current --fetch`
with Blood 0.0.26, nm, ldd and the normal test prerequisites.
The [ABI runner](../tests/bench/abi.sh) exports the pinned port into
a temporary directory and adds `-fPIC` to the two packages compiling C
objects for the shared libraries. This fixes a Fedora linker relocation
against stderr. For the 0.1.6 pin it also builds the port's assembly entry
points and uses its upstream link order. No system installation or desktop-wide override is needed.

The test checks the loader path and all 22 client and 42 server imports.
It runs the same two SDK binaries with all four combinations of system and
port libraries. Two more pairings use the port on the SDK side and bwl as
the independent peer. All six passed locally. Tests cover XDG configuration,
SHM pixels and close. The bwl compositor also captured the 640 × 360 to
321 × 181 resize. This exercises a subset of the port's API. The echo
benchmark separately uses the port's Blood package.

---

# Historical 0.1.4 interoperability with ribelo/bwl

Use the v0.1.4 SDK tag for the commands and revisions in this section.

Run from the SDK root on Linux x86-64 with Blood, Git, a C23 compiler,
pkg-config, Wayland development files and wayland-protocols. The optional
benchmark also uses wayland-scanner and the C launcher in tests/bench/peer.c.

```sh
tests/interop.sh --fetch
tests/interop.sh --current --fetch
tests/interop.sh --current --bench --fetch
```

Replace `--fetch` with a checkout containing the selected commit for offline use.
Both choices use Git objects and ignore local peer edits. The default preserves
[61fefe7](https://github.com/ribelo/bwl/commit/61fefe76a2be861da8c8dadbf5ef705277ae30a8).
The 0.1.4 `--current` option pinned [8cb28ae247](https://github.com/ribelo/bwl/commit/8cb28ae2479d22597f7a5affc6ea8beaed7bc5a2),
the upstream HEAD checked on 2026-12-28. It never follows a moving branch.

The temporary peer package includes the original runtime, generated protocols
and SCM shim. The harness omits upstream XML generation and tests, removes their
dependencies from the temporary manifest and supplies its own entry points.
Each pair runs as separate processes on a private socket with a 15-second deadline.

## Window results

Both directions passed on both pins with Blood 0.0.23 (304e45c1), Wayland
1.26.0, wayland-protocols 1.50 and GCC 16.2.1 in release builds.

- The SDK window presented XRGB8888 SHM at 640×360. The bwl compositor captured
  it, requested 321×181 and captured the resized buffer. Both captures passed
  length and dark-corner / bright-sun pixel checks. The SDK received both frame
  callbacks, released buffers and closed.
- The bwl client presented a 640×360 RGBA canvas. The SDK headless server
  checked two SHM pixels. The client observed frame completion before close.

This covers XDG toplevel and SHM on private displays. It does not exercise
DMA-BUF, physical outputs, input or the upstream test suite.

## Optional echo results

`--current --bench` runs the window checks first, then tests the bwl adapter
against the SDK, the native transport and C libwayland in both directions. The adapter uses bwl
SocketIo, ConnBuf, generated core bindings and WireReader/WireWriter. It
hand-codes only the demo echo, reply and destroy messages on a trusted blocking
socketpair. It bypasses the high-level compositor and window APIs.

Each client checks serial order, object and payload for 1,024 warmup echoes
and 8,192 timed echoes. Nine rounds of 16 combinations at two batch
sizes produced [288 samples](perf/desktop/ribelo.tsv) and 2,654,208
checked replies, including warmup. Blood 0.0.23, release builds and CPU 8
on the [test host](PERFORMANCE.md). Other builds ran concurrently.
Each row reports elapsed nanoseconds for 8,192 timed replies. Recompute
medians with `python3 benchmarks/report.py`.

| Matched pair | 1 outstanding (µs) | 32 outstanding (µs) |
| --- | ---: | ---: |
| Default SDK | 24.666 | 2.469 |
| Native SDK | 18.101 | 0.716 |
| bwl | 15.223 | 0.627 |
| C | 21.053 | 1.666 |

The bwl adapter led both matched-pair medians. It uses a blocking socket
with a process-level timeout. The SDK uses nonblocking sockets, runtime
schema and lifetime checks and deadline-based dispatch. These are different
API costs. These results cannot rank compositor rendering, or be pooled
with the Bloodland series run under different load. The initial three-round
unrestricted-affinity smoke run checked only mixed pairs and is superseded
by this matrix.

```sh
BENCH_ROUNDS=9 taskset -c 8 tests/interop.sh --current --bench --fetch >run.log
sed -n '/^round/,$p' run.log >ribelo.tsv
```
