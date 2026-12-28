# Interoperability with ribelo/bwl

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
`--current` pins [8cb28ae247](https://github.com/ribelo/bwl/commit/8cb28ae2479d22597f7a5affc6ea8beaed7bc5a2),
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
