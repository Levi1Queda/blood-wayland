# Six-way echo comparison • 0.1.8 preview

On 2026-12-30 we measured [648 samples](perf/0.1.8/echo.tsv) across
36 client/server pairings on Fedora 45 x86-64. The two processes shared
logical CPU 8 of a Ryzen 5 PRO 4650U. All Blood adapters used Blood
0.0.28 (`de7e0ab5`) in release mode. The C reference and standard
SDK used libwayland 1.26.0. Each of nine rounds rotated the starting
pair, warmed up with 1,024 messages and timed 8,192 checked echoes.

Median microseconds per reply for matching client and server implementations,
rounded to three decimal places.

| Client and server | One outstanding | 32 outstanding |
| --- | ---: | ---: |
| Experimental native transport | 10.431 | 0.422 |
| ribelo/bwl | 11.290 | 0.435 |
| Bloodland | 12.505 | 0.476 |
| libwayland-blood | 13.346 | 0.872 |
| C reference | 15.148 | 1.205 |
| Default SDK via libwayland | 16.382 | 1.307 |

The experimental native pair took less time per reply than bwl in all
nine rounds at each batch size. The default SDK pair took the most
time at both sizes. With 32 outstanding, the figures measure amortized
cost per reply. The small differences are specific to these adapters,
this machine and this run. The test measures message exchange only.
It cannot establish GPU throughput, frame latency or overall app speed.

## Reproduce the 0.1.8 matrix

Use local Git checkouts with the [pinned revisions](INTEROP.md#018-peer-revisions)
at `$PEERS/bwl`, `$PEERS/land` and `$PEERS/port`. The runner builds from
Git objects in a temporary directory. The Bloodland and libwayland-blood
scanner locks are regenerated there to use the compiler's XML package.
The bwl adapter omits its test and generator packages.

```sh
mkdir -p results/0.1.8
MATRIX_PEERS="$PEERS" BENCH_ROUNDS=9 taskset -c 8 tests/interop.sh --v018 --bench "$PEERS/bwl" > results/run.log
sed -n '/^round[[:space:]]client/,$p' results/run.log > results/0.1.8/echo.tsv
python3 benchmarks/report.py results/0.1.8
```

# Standard SDK transport • 0.1.7 development measurements

[21 paired rounds](perf/0.1.7/echo-paired.tsv) compared `v0.1.6` (`e8d62cb`)
with the development SDK on Fedora 45 x86-64, logical CPU 4 of a Ryzen 5
PRO 4650U. Both builds used Blood 0.0.26 (9278c48e) in release mode, Clang
23.1.8 and libwayland 1.26.0. GCC 16.2.1 built the independent C peer.
Each round alternated which SDK ran first, warmed up with 1,024 echoes
and timed 8,192 checked replies. Times are µs per reply. p95 is the 95th
percentile of the per-round times.

| Pair (client / server) | In flight | Median 0.1.6 → candidate | p95 0.1.6 → candidate |
| --- | ---: | ---: | ---: |
| SDK / SDK | 1 | 16.589 → 16.387 | 17.028 → 17.140 |
| SDK / SDK | 32 | 1.397 → 1.293 | 1.451 → 1.341 |
| SDK / C | 1 | 15.433 → 15.441 | 15.982 → 16.131 |
| SDK / C | 32 | 1.260 → 1.233 | 1.330 → 1.350 |
| C / SDK | 1 | 16.118 → 16.129 | 16.631 → 16.518 |
| C / SDK | 32 | 1.348 → 1.271 | 1.403 → 1.329 |

The full SDK reduced the 32-in-flight median by **7.43%** against a 10%
target. Its p95 rose 0.66% with one in flight and fell 7.54% with 32.
The split runs indicate a larger improvement in the server. The packed
transport produced identical binaries and served as a timing control.

The standard SDK prepares argument layouts when creating libwayland's
message tables and copies argument words in bulk. It also reuses layout
and resource lookups for consecutive messages. The echo client uses
ordinary `dispatch` and the example server uses `dispatch_into`. Both use
the SDK's generated typed send and decode methods.

```sh
base=$(mktemp -d)
git archive v0.1.6 | tar -x -C "$base"
BENCH_CPU=4 BENCH_SPLIT=1 BENCH_ROUNDS=21 tests/bench/paired.sh "$base" /tmp/echo-017.tsv
```

The [dispatch benchmark](perf/0.1.7/dispatch.tsv) runs both peers on one
thread. With one client and one proxy, the median for 8,192 replies was
9.408 ms with owned `dispatch` and 8.880 ms with `dispatch_into` and
borrowed send arguments. The owned path measured 16,896 Blood heap
allocations (3,543,040 bytes). The reusable path measured zero Blood
heap allocations after warmup. The counters cover the Blood heap.

```sh
taskset -c 4 benchmarks/dispatch.sh > /tmp/dispatch-017.tsv
```

# Desktop Bridge client ABI

Fedora 45 x86-64, Ryzen 5 PRO 4650U, CPU 8, Blood 0.0.26 (9278c48e)
release, GCC 16.2.1, Wayland 1.26.0, 29 December 2026. These measurements
cover private socket traffic on one host. They do not measure graphics,
input latency or performance on other machines.

## C roundtrip latency

The [benchmark](../tests/abi/client/latency.c) links one C executable
against the system headers. The installed libwayland-server services all
three clients. The runner checks the library actually loaded, uses a
private socket, warms up for 1,024 calls and measures 8,192 synchronous
`wl_display_roundtrip` calls with CLOCK_MONOTONIC. Startup, connection
and teardown are outside the timer. The client and server share one CPU.

[15 rotated rounds](perf/0.1.6/client-abi.tsv) gave these microseconds per call.

| Client | Minimum | Median | Maximum |
| --- | ---: | ---: | ---: |
| RC1 prototype | 14.339 | 14.450 | 14.867 |
| RC2 prototype | 12.668 | 12.818 | 13.474 |
| System client | 14.809 | 14.913 | 15.516 |

The median fell **11.3% against RC1**. RC2 finished ahead in 15 of 15
paired runs. It packs sync requests in fixed storage and can consume
multiple events per read. The system library implements a broader API.
The [first pass](perf/0.1.6/client-abi-first.tsv) preceded the final
retired-callback and delete-ID handling changes.

## SDK echo control

The first sequential series ([RC1](perf/0.1.6/echo-rc1.tsv),
[RC2](perf/0.1.6/echo-rc2.tsv)) showed a 4.4% higher median for packed
batches. A [paired repeat](perf/0.1.6/echo-paired.tsv) alternated which
build ran first in 21 rounds. Both SDKs used the same test sources and
produced byte-identical client, server and packed transport binaries.
The isolated C prototype is not linked into these applications.

| Transport | In flight | RC1 µs/reply | RC2 µs/reply |
| --- | ---: | ---: | ---: |
| SDK via libwayland | 1 | 16.476 | 16.422 |
| SDK via libwayland | 32 | 1.392 | 1.387 |
| Native packed | 1 | 10.493 | 10.427 |
| Native packed | 32 | 0.419 | 0.417 |

All four paired medians differed by less than 0.7%. Treat this as run
variation. Batch results are amortized throughput. Each sample checks
1,024 warmup echoes and 8,192 timed replies.

## Reproduce the comparison

Use the same compiler for both builds. Set BASE to the extracted RC1
source directory, or a checkout of the initial validation revision
`1f47ea0`. Choose an available CPU and output paths that do not exist.
The paired script prints the binary hashes for both builds.

```sh
BENCH_CPU=8 BENCH_ROUNDS=15 ABI_BASELINE="$BASE" ABI_BENCH_TSV=/tmp/abi.tsv tests/client-abi.sh
BENCH_CPU=8 BENCH_ROUNDS=21 tests/bench/paired.sh "$BASE" /tmp/paired.tsv
BENCH_CPU=8 BENCH_ROUNDS=9 BENCH_NATIVE=1 BENCH_TSV=/tmp/echo.tsv tests/bench.sh echo
```

## Six-way echo study for 0.1.6

On 29 December 2026 we ran the [pinned peers](INTEROP.md) with Blood
0.0.26 in release mode, libwayland 1.26.0 and GCC 16.2.1 on Fedora 45
x86-64. Both processes ran on logical CPU 8 of a Ryzen 5 PRO 4650U.
The host also ran other workloads. The [1,296 samples](perf/0.1.6/echo.tsv)
include two runs of nine rotations, all 36 client/server combinations
and both batch sizes. Each sample checks 1,024 warmups and 8,192 timed
replies. Rounds 10–18 restart the pairing order from the first run.

Medians in microseconds per checked reply, using matching clients and servers.

| Pair | One in flight | 32 in flight |
| --- | ---: | ---: |
| Native packed | 10.726 | 0.427 |
| ribelo/bwl 335d45f | 11.625 | 0.443 |
| Bloodland accc40d | 12.801 | 0.490 |
| libwayland-blood 3237cc9 | 13.616 | 0.907 |
| System libwayland C | 15.665 | 1.257 |
| SDK via libwayland | 16.973 | 1.484 |

Native packed finished ahead of bwl in 18/18 individual and 13/18
batched rounds. Both adapters use blocking reads with an external
deadline. The default SDK trailed the system C pair in both columns.
The port uses its generated Blood API in this study. The [C ABI
experiment](CLIENT-ABI.md) has a different workload. These numbers do
not measure window rendering, GPU throughput or real frame latency.

### Repeat the two runs

Use Git checkouts at `$PEERS/bwl`, `$PEERS/land` and `$PEERS/port` with
the exact revisions in [INTEROP.md](INTEROP.md). The builds use a temporary
workspace. The first run may fetch the XML dependency. The second adds
the shared-library window checks before timing begins.

```sh
export BLOOD_TOOLCHAIN=local MATRIX_PEERS="$PEERS" BENCH_ROUNDS=9
taskset -c 8 tests/interop.sh --current --bench "$PEERS/bwl" > first.log
ABI_PORT="$PEERS/port" taskset -c 8 tests/interop.sh --current --bench "$PEERS/bwl" > second.log
python3 benchmarks/report.py docs/perf/0.1.6
```

The last command recomputes the archived medians. For a local series, keep
the TSV header from the first log, append the data rows from both logs and
add nine to the second run's round indices.

# Native Performance • 0.1.5 development measurements

Fedora 45 x86-64, Ryzen 5 PRO 4650U, logical CPU 8, Blood 0.0.23
(304e45c1) release, GCC 16.2.1, libwayland 1.26.0. Local measurements on
28 December 2026. The host also ran a reconnect test on CPU 0. Compilers
shared the host during both the echo and frame series. Use `python3 benchmarks/report.py`
to verify the sample counts and recompute these medians. Run
`python3 benchmarks/report.py docs/perf/0.1.5` for only this series.
An explicit directory containing echo.tsv can be outside this checkout.

## Six implementations in one run

Each [echo sample](perf/0.1.5/echo.tsv) used two processes and a private
socket pair. All 36 client/server pairings ran in nine rotations with one
and 32 requests outstanding. Each client checked 1,024 warmup replies and
8,192 measured replies for a serial and the text `wayland`. The 648 samples
cover 5,971,968 verified replies including warmup. Matched pairs follow,
in microseconds per reply. The second column measures amortized throughput.

| Pair | One in flight | 32 in flight |
| --- | ---: | ---: |
| Native packed | 14.411 | 0.542 |
| ribelo/bwl aa7d38f | 15.584 | 0.609 |
| Bloodland accc40d | 17.112 | 0.721 |
| C libwayland | 20.297 | 1.684 |
| libwayland-blood 62082a1 | 21.281 | 2.156 |
| SDK via libwayland | 22.196 | 1.884 |

Native led bwl in 8/9 individual and 6/9 batched rounds. Against Bloodland the
counts were 8/9 and 9/9. The native and bwl adapters use
blocking reads on the launcher's trusted socket with a 12-second external
deadline. Native retains checked packed encoders and decoders. Its normal
timed dispatch, the experimental window API and the other peers use
different paths. The bwl adapter implements the three custom messages by
hand. Measurements concern this protocol only. The SDK server example now
reuses event batches. The default client still receives owned batches.
The default SDK remains slower than C in both columns. These measurements
use the blocking path. See the [independent I/O test](NATIVE.md#drive-reads-and-writes-separately)
for the separate nonblocking API and the [scale study](INTEROP.md#native-client-scaling)
for window behavior.

[Allocation series](perf/0.1.5/scale.tsv) on the single-thread scale
fixture with owned dispatch counted 16,896 Blood heap allocations per
8,192 replies in each of 42 samples, down 32.65% from the
[0.1.4 fixture](perf/desktop/dispatch.tsv). Borrowed send arguments avoid
one temporary vector per call. The count excludes native allocations.

## Frame delivery

[180 measurements](perf/0.1.5/frames.tsv) across nine rotations.
Each sample averages 16 frames at 1080p or four at 4K after two warmups.
The client starts with an existing image. Every path includes attachment,
commit, a complete server read, pixel checks, release and client dispatch.

| 3840 × 2160, milliseconds per frame | XRGB8888 | ARGB8888 |
| --- | ---: | ---: |
| Full upload, pread | 19.156 | 19.846 |
| 64 × 64 damage, pread | 12.979 | 13.598 |
| Full upload, sealed pool mapping | 13.499 | 14.439 |

The optional sealed path met 16.67 ms in 8/9 XRGB and 6/9 ARGB round
averages. The slowest were 25.859 and 27.207 ms. This is a transfer
test with copies on both sides. It excludes rasterization, physical
presentation and GPU scanout. A steady 60 Hz desktop remains unverified.

## Reproduce 0.1.5

Use the v0.1.5 SDK tag and local Git checkouts at `$PEERS/bwl`, `$PEERS/port` and
`$PEERS/land` containing the [pinned commits](INTEROP.md).
Use Blood 0.0.23 and a CPU allowed by the local scheduler. The adapters
build in temporary directories and may fetch their locked XML packages.

```sh
MATRIX_PEERS="$PEERS" ABI_PORT="$PEERS/port" BENCH_ROUNDS=9 \
    taskset -c 8 tests/interop.sh --current --bench "$PEERS/bwl" >run.log
sed -n '/^round/,$p' run.log >echo.tsv
BENCH_CPU=8 tests/bench.sh scale shm
BENCH_CPU=0 tests/bench.sh soak
```

The soak preset runs four clients at a time for two hours. Override
`STRESS_SECONDS` and `STRESS_CLIENTS` for shorter checks. Each wave
checks replies, reconnects and samples server RSS and descriptor counts.

---

# Desktop Ready measurements

Development snapshots on 2026-12-27, based on 56b598d plus the local
0.1.4 changes. Linux x86-64, Fedora 45, AMD Ryzen 5 PRO 4650U, Blood
0.0.23 (304e45c1), Clang 23.1.8, GCC 16.2.1, libwayland 1.26.0,
wayland-protocols 1.50. Release builds without runtime scrubbing.
The machine was shared, including concurrent compiler processes.
These are observations from one machine. Timing is sensitive to power
state and other work. No statistical significance is claimed.

Run `python3 benchmarks/report.py` for medians and nearest-rank percentiles
of the [raw samples](perf/desktop/). All runs use private sockets.
The experiments target different paths. Do not mix their denominators.

## Native transport comparison, 2026-12-28

A later [four-way run](perf/desktop/native.tsv) compared the experimental
native backend, the default SDK, C libwayland and Bloodland accc40d on
the same host. Release mode, Blood 0.0.23, CPU 8, libwayland 1.26.0.
Nine rounds rotated 16 client/server pairs at two batch sizes. Each
of the 288 process pairs checked 1,024 warmup replies and 8,192 timed
replies. The response was the serial and the string `wayland`.

| Matched pair | 1 outstanding (µs) | 32 outstanding (µs) |
| --- | ---: | ---: |
| SDK via libwayland | 16.400 | 1.412 |
| SDK via wlnative | 12.727 | 0.486 |
| Bloodland | 12.591 | 0.490 |
| C via libwayland | 15.032 | 1.186 |

The [native adapter](../tests/native-bench/main.blood) uses checked
packed messages for the numeric prefix and text, and general dispatch
for registry, sync and lifecycle. It drains before reading again.
The default SDK still returns owned batches. The native pair took about
66% less time per checked reply at batch 32 than the default SDK in
this run. This compares two APIs and transports. It does not establish
a speedup for the default library. Native's range was 0.464–0.510 µs
against Bloodland's 0.467–0.515 µs. Bloodland had the lower median at
batch 1. Neither series establishes a consistent winner. The native
path is opt-in and does not replace wlwindow's libwayland connection.

```sh
BENCH_NATIVE=1 BENCH_ROUNDS=9 BENCH_TSV=native.tsv taskset -c 8 tests/compare.sh --bloodland /path/to/bloodland
```

[Independent bwl transport and window checks](INTEROP.md) use a separate
series. The ribelo/bwl adapter led both matched-pair medians in that run. Compare rows only within a series.

## Dispatch

One thread drives client and server, same XML, 32 in flight, 1,024 warmup,
8,192 checked replies per measurement. [0.1.3](perf/desktop/v013.tsv)
is a separate seven-round run from `git archive v0.1.3` using
`BENCH_CPU=8 tests/bench.sh scale alloc`. The tag predates post-release
SHM and runtime changes. [0.1.4](perf/desktop/dispatch.tsv) alternates
storage modes over nine rounds on CPU 8. The new path keeps the caller's
fixed argument array and two Batch values alive through warmup and timing.

| Clients / proxies | Owned ms | Reused ms | Owned allocations | Reused allocations |
| --- | ---: | ---: | ---: | ---: |
| 1 / 1 | 9.538 | 9.393 | 25,088 | 0 |
| 100 / 1 | 10.044 | 9.738 | 25,088 | 0 |
| 1 / 10,000 | 9.716 | 9.410 | 25,088 | 0 |

The tag's 1/1 median was 15.282 ms and 25,088 Blood heap allocations
(5,705,728 bytes). The default API still allocates exactly that many.
The opt-in path reached the 50% reduction target and zero Blood heap
allocations in all 27 samples. Both modes measured zero Blood buffer
copies. These counters exclude native allocations, FFI copies, kernel
buffers and GPU memory. In particular the callback arena may allocate
overflow blocks via calloc. Longer strings, arrays, new objects, larger
batches, tracing and descriptor churn can allocate. There is no general
allocation-free guarantee.

The tag profile attributed 9,216 allocations each including warmup to
the caller's Vec literal, client decode and server decode. Reuse preserves
the indexed proxy lookup, checked encoders and owned values. Batch retains
at most 1,024 spare argument vectors plus its event capacity. Each event is
still decoded and each string crosses the callback boundary. Median RSS
at 10,000 proxies was 7,500 KiB owned and 7,504 KiB reused. Destroying
10,000 proxies took 9.951 and 10.086 ms respectively. The small timing
differences overlap, including slower individual reuse samples. There was
no isolated FFI microbenchmark or hardware cache study.

## Active clients and idle CPU

[Concurrent run](perf/desktop/concurrent.tsv) launches 100 independent
Blood clients. Each checks 1,024 echoes and blocks on stdin. The server's
open FD count rose from 9 to 209. During 5.007 s idle, RSS held at
3,116 KiB and the server accumulated zero user + system ticks at 100 Hz.
Sub-tick usage is unresolved. After a barrier release, 819,200 checked
echoes completed in 1.173 s (698,460 echoes/s), including process teardown.
The server consumed 112 ticks, approximately 95.5% of one core. Client
times for the entire 8,192-reply workload were p50 1,158.768 ms, p95
1,165.827 ms and p99 1,167.400 ms. Final RSS was 3,500 KiB and FDs
returned to 9. CPU affinity was unrestricted.

[Reconnect stress log](perf/desktop/stress.log) uses a different server
run and groups of 100 processes. After the first warmup group, 17,100
connections verified 157,593,600 request/reply pairs in 150 seconds,
including each connection's warmup. Samples between groups showed 9 FDs
and RSS 4,392–4,400 KiB. This exceeded 10 million messages. The samples
do not measure peak memory during each group or rule out long-term leaks.

## Typed echo comparisons

The [launcher](../tests/compare.sh) rotates all nine client/server pairs
over nine rounds per study, 1,024 warmups and 8,192 measured replies,
separate processes on CPU 8. C uses wayland-scanner and -O3. The Blood SDK
uses typed calls and owned dispatch. The other peers use their own
generators and adapters. Medians in microseconds per reply for same-library
pairs follow. Raw files include cross-pairs.

| Series | One in flight | 32 in flight |
| --- | ---: | ---: |
| [Bloodland series](perf/desktop/bloodland.tsv) · SDK | 19.451 | 1.714 |
| C | 18.779 | 1.516 |
| Bloodland accc40d | 14.669 | 0.545 |
| [Port series](perf/desktop/port.tsv) · SDK | 17.509 | 1.546 |
| C | 15.574 | 1.296 |
| libwayland-blood 62082a1 | 16.844 | 1.713 |

Bloodland led both batch sizes in its series. C beat the SDK in both.
The SDK beat the port at batch 32 and lost at batch 1. Compared to the
[earlier port study](perf/2026-12-27.md), the SDK's 32-in-flight time rose
from 1.351 to 1.546 µs. C also rose from 1.190 to 1.296 µs. Different
load and sample counts prevent attributing that change to a specific
commit. These comparisons do not use dispatch_into.

## Pixels and presentation

[Frame delivery](perf/desktop/frames.tsv) on CPU 8 times a prefilled image
through upload, attachment, full damage, commit, server read, pixel checks
and release. Two warmups followed by 16 frames at 1080p or four at 4K,
nine rotations. Median milliseconds per frame follow.

| Size and format | Fresh + rows | Fresh + rectangle | Mapped reuse |
| --- | ---: | ---: | ---: |
| 1920×1080 XRGB | 9.788 | 9.350 | 4.736 |
| 1920×1080 ARGB | 9.707 | 9.199 | 4.594 |
| 3840×2160 XRGB | 38.623 | 37.426 | 18.196 |
| 3840×2160 ARGB | 39.268 | 37.885 | 18.299 |

Mapped reuse still copies the complete image, even with partial damage.
The 4K result exceeds a 16.67 ms frame budget before rasterization.
[GPU verification](EGL.md) is separate. An FD transfer or a matching
image does not demonstrate zero-copy.

[Pacing samples](perf/desktop/pacing.tsv) use a private Cage headless
1280×720 Pixman output, 16 warmup frames and 256 measured frames.
One submission outstanding in a triple swapchain. Measure from immediately
before App.present to the compositor's CLOCK_MONOTONIC presentation stamp
and to dispatch of the frame callback. The compositor reported zero for
the refresh period. Presentation p50/p95/p99 were 15.936/16.004/16.062 ms.
Callback delivery was 16.032/16.162/16.967 ms. No physical refresh,
scanout, input-to-photon latency or end-user GPU performance was measured.

## Reproduce

Choose an allowed CPU on your host. The comparative runs require local
checkouts of the [pinned peer revisions](TESTING.md#benchmark).
The barrier test and stress test launch 100 local processes.

```sh
taskset -c 8 benchmarks/dispatch.sh >dispatch.tsv
python3 benchmarks/concurrent.py >concurrent.tsv
STRESS_SECONDS=150 STRESS_CLIENTS=100 tests/bench.sh stress
BENCH_CPU=8 tests/bench.sh shm
benchmarks/pacing.sh >pacing.tsv
BENCH_ROUNDS=9 BENCH_TSV=port.tsv taskset -c 8 tests/compare.sh --libwayland-blood /path/to/libwayland-blood
BENCH_ROUNDS=9 BENCH_TSV=bloodland.tsv taskset -c 8 tests/compare.sh --bloodland /path/to/bloodland
python3 benchmarks/report.py
```

The scale and SHM scripts print environment metadata before their TSV
headers. Store the rows from the header onward. The stress log's Git ID
identifies the base revision, since this development build was uncommitted.
Measurements were collected during implementation and are not a benchmark
of a published artifact.
