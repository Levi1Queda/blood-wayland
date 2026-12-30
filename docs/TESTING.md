# Compatibility and testing

The supported ABI is little-endian Linux x86-64. The 0.1.4 release checks used Blood 0.0.23 and 0.0.25, libwayland 1.26.0 and wayland-protocols 1.50. Pin generated packages by revision while the API is in preview.

The 0.1.8 preview pins Blood 0.0.28. The optional
[Vulkan check](EXTERNAL-RENDERER.md) uses Mesa lavapipe on Linux x86-64.
[Hardware verification](EXTERNAL-RENDERER.md#hardware-check) runs separately
with `examples/headless-gpu.sh`. The [two-plane test](EGL.md#nv12-and-drm-syncobj-timelines) supports
`tests/planes.sh --check` offline and `tests/planes.sh --release` on hardware.
The standard suite needs no Vulkan
development files. `tests/window-sdk.sh` exercises both the SDK swapchain
and caller-owned buffers on the same CPU-only fixture.

The 0.1.7 workspace pinned Blood 0.0.26. Core compatibility tests also cover 0.0.23 and 0.0.25. See the [verification log](RELEASE.md) for the current matrix. Desktop Ready results below describe 0.1.4. Each compiler uses a separate workspace. The previously published 0.1.3 suite had 22 tests. [Current coverage](PROTOCOLS.md) distinguishes hardware, live compositors and controlled protocol peers. All three scanner modes matched the system scanner for 202 interfaces, 1,003 messages and 63 notices across 64 XML files. The checks below exercise a subset of those protocols over live connections.

| Environment | Coverage |
| --- | --- |
| Private Blood client and server | Registry version selection, timed queues, resource reuse, file descriptors, bounded traces, SHM pool lifetimes, out-of-order buffer releases, DMA-BUF format tables, typed decoders and protocol errors |
| [Viewport and fractional scale](../tests/multi/viewport.blood) | One surface, 125% preferred scale, fixed-point source coordinates, 640 × 360 destination and teardown over a private socket |
| Independent C peers | Version negotiation, echo, object and descriptor transfer, resize and delayed buffer release |
| [bwl 61fefe7 and 8cb28ae247](INTEROP.md) | SDK client on bwl maps, resizes and presents a captured frame. The bwl client on the SDK server maps, presents a 640 × 360 frame and handles close. |
| Weston 15.0.2 with Pixman | Isolated xdg-shell window at 640 × 360, frame completion and shutdown |
| Cage with Pixman | Isolated xdg-shell window, frame completion and shutdown |
| [Historical 0.1.3 SHM clients](../tests/probe/main.blood) | One frame each from foot 1.28.0 (636 × 320), a GTK 4.24.2 window with Cairo (360 × 220) and the libwayland-blood window at `62082a1` (320 × 240) |
| Mar Morto | Separate local compositor with SDK and bwl clients, two frames, resize and shutdown. [Captured SDK frames](COOKBOOK.md#consume-the-sdk-from-a-compositor) |

The client supports one reader per connection. Dynamic `new_id` is supported for registry binding. See the [client](LOOP.md) and [server](SERVER.md#shared-memory) guides for ownership rules and supported SHM formats.

## 0.1.6 development checks

- [Virtual outputs](VIRTUAL-OUTPUTS.md) exercise independent presentation,
  explicit scaling and hotplug during a move or resize.
- [Client ABI](CLIENT-ABI.md) compares a single C executable with two libraries.
- [Official UI adapter](UI-ADAPTER.md) drives two windows in a private session.

### Nested desktop startup

`tests/sdk.sh --release` runs a [private parent](../tests/desktop_parent/main.blood)
against the real nested desktop. It queues a child registry request and
waits for two XDG ping replies before allowing the initial configure.
The child must receive no globals during the wait. A 720 × 480 parent
must give the child a first configure of 432 × 320. A separate run sends
close instead of configure and checks for a clean exit without an ack.
Each pair has a ten-second deadline and must remove its sockets.

## 0.1.5 Native Performance

| Component | Local verification | Scope |
| --- | --- | --- |
| Native I/O | [Reactor tests](../tests/native/reactor_tests.blood) | Byte budgets, owned text, partial reads, descriptor transfer and generation reuse |
| XDG native window | tests/native.sh | Native-only linkage, two pixel-checked frames, resize, ping and delayed release |
| Fractional scale | [Five-frame pair](../examples/headless-scale.sh) | Viewport mapping at 125%, 150% and a resize to 100% |
| Virtual outputs | tests/compositor.sh | Per-output demand, callback isolation, spanning surfaces, power and hotplug |
| Official UI | [Isolated UI runner](EXPERIMENTS.md#official-blood-ui-on-a-private-wayland-display) | Blood 0.0.26 scene layout, click and two software frames |
| EGL window ABI | [C consumer](EXPERIMENTS.md#experimental-libwayland-egl-abi) | Four symbols and simulated driver callbacks on Linux x86-64 |
| Privileged protocols | tests/compositor.sh | Private grants, import revocation, both selections and window state |
| Independent data control | `WL_CLIPBOARD_TEST=1 tests/compositor.sh` | wl-copy and wl-paste 2.3.0 on two private sockets |
| Shared libraries | [ABI runner](INTEROP.md) | Six combinations of port, system and independent bwl peers |
| 4K and dispatch | [Samples and commands](PERFORMANCE.md) | Measured transfer times on one host |
| Stability | tests/bench.sh soak | [37 min 15 s recorded](RELEASE.md#partial-stability-run) of the two-hour preset |

## Desktop Ready follow-up, 2026-12-28

Blood 0.0.23 (304e45c1) and 0.0.25 (e480e909) ran in separate temporary
copies with the existing 0.0.23 workspace pin. The 0.0.25 archive was
verified against the digest below. The same Fedora 45 host, system XML
and signed temporary Weston packages were used.

- `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release --headless --weston` with WPET passed on both compilers. It checks both backends, Cage and Weston, the Git consumers, desktop and SDK examples. There were 66 unit test executions per compiler, including 13 native cases and seven repeated compositor and inspector cases. The additional malformed packed frame test passed in a separate scrubbed release run of `tests/native.sh` on both compilers (14/14), bringing the combined coverage to 60 distinct unit cases. GPU tests from the previous run are listed separately.
- A real private workspace switch reached the panel through manager.done. The compositor tests verified foreign window lifetimes, quota isolation, duplicate dialogs and gesture routing. The security-context peer exercised nonblocking listener validation, limits, scoped globals, hangup and descriptor cleanup under a 64-FD ceiling. The broker is optional. The demo never grants issuer access.
- On 0.0.23, all six templates built. The locked panel project switched to workspace 3. AddressSanitizer with leak detection passed `tests/asan.sh`. The new [capture](showcase/desktop.gif) includes four workspace buttons, Paint, Notes and Wpet rebuilt from the sibling sources in isolation.
- [Native comparison](PERFORMANCE.md) and [ribelo/bwl comparison](INTEROP.md) used independent nine-round runs. The 576 samples include all client/server pairings within each run. The default SDK remains slower than the experimental packed path. The latest tested ribelo revision is 8cb28ae247. No general speed or feature leadership is claimed.
- Remaining gaps include multi-output configuration and power, foreign window management, xdg-foreign, privileged data control, hardware-level input and a GPU compositor backend. No publication or hosted CI run was performed.

## 0.1.4 Desktop Ready development verification, 2026-12-27

Base 56b598d plus the local SDK changes. Local Fedora 45 x86-64 host,
Clang 23.1.8, GCC 16.2.1, libwayland and wayland-scanner 1.26.0,
wayland-protocols 1.50, libxkbcommon 1.13.1, Cage 0.3.1 and Weston
15.0.2 with Pixman. Weston ran from signed Fedora 45 RPMs extracted into
a temporary directory. No system installation or active session was used
for these checks.

- Blood 0.0.23 (304e45c1, store ce5d0f30) and the official
  [0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25)
  (store e480e909) passed in separate temporary copies. The 0.0.25 Linux
  x86-64 archive SHA-256 was
  `0c5e90877eda2a174500dbe02f37b35b0c5e771a7e60919b3eb42cb517fd7e84`.
  Rechecked the latest release on 2026-12-28. Keep the 0.0.23 pin for
  existing consumers. No tested SDK feature required a compiler migration.
- For each compiler, ran `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release --headless --weston` with WPET set to the
  local test binary. Both passed checks, lint, scanner builds, separate
  Git clients and servers, the combined Git consumer, private C and Blood
  peers, high-level extension fixtures and nested client lifecycles.
- Each verifier executed 65 passing Blood test cases across its invocations
  (24 scanner, 4 Git client, 1 window drawing, 12 native, 5 compositor,
  17 SDK workspace, 2 inspector). The workspace includes the five
  compositor and two inspector tests again, giving 58 distinct unit tests.
  Integration executables and shell checks are additional. All three
  generator modes matched 60 XMLs, 191 interfaces, 928 messages and 59
  notices. Both sides checked with core plus 36 stable/staging XMLs.
- The 18-line application submitted a 640×360 frame to the private probe.
  The native endpoint linked only libc, presented on Cage and Weston,
  and exchanged messages with both libwayland-backed SDK roles.
  The 171-line desktop nested over the headless backend with two XDG
  clients and Wpet's 144×120 overlay. Two application processes verified
  393,216 UTF-8 bytes over the core clipboard. Cage exposed 24 globals,
  one seat and one output to the redacted trace and live doctor tests.
- With the same scrubbing and cache settings, both compilers also passed
  `tests/gpu.sh --release` (two unit tests and real acquire/release fences)
  and `tests/egl.sh --release --headless --dmabuf` (four unit tests,
  Radeon and llvmpipe draws, Cage, fallback and four animation callbacks).
  On AMD Radeon Graphics, radeonsi, renoir, ACO, DRM 3.64, single-plane
  ABGR8888 with implicit modifier and stride 1280 matched 230,400 bytes.
  The private fence test uses one process and shared EGL context.
- Additional 0.0.23 checks included AddressSanitizer with leak detection
  on multi, desktop and clipboard, six clean bwl template builds, repeated
  scanner corpus comparison, reproducible Git export, ribelo/bwl 61fefe7
  in both directions, Mar Morto b827537 resize, and an isolated build
  of Wpet 4cc238b against the SDK. The capture ran Panel, Paint, Notes
  and Wpet under Blood Desktop nested in Cage.
- On 2026-12-28 the development verifier passed again on 0.0.23.
  An additional scrubbed, uncached 0.0.23 release run of tests/window-sdk.sh
  checked retry after invalid UTF-8 on the primary selection and source-side
  drag cancellation. These last two fixture assertions postdate the two-compiler run.
  The offline site check covers six pages and 21 indexed guides.
- Cage logged unavailable Xwayland and DRM lease support on its headless
  backend. The native Wayland cases passed. Hardware input, full IME
  engines, arbitrary external GPU imports, multiple physical outputs,
  direct scanout, zero-copy, DRM/KMS session management and Vulkan remain
  unverified or unimplemented. Timings and regressions are in
  [Performance](PERFORMANCE.md). The CI matrix is configured locally.
  No hosted CI, release, tags or publication are implied.

## Desktop Ready checks

- `tests/verify.sh` includes the core checks below, external Git consumers, scanner fixtures when Python is present, native transport and compositor tests. The release profile adds the high-level extension peer, example suite and CLI. Pass WPET as an absolute executable path for the overlay case. Only --live uses the session registry.
- `tests/window-sdk.sh --release` drives deterministic client extension traffic. `tests/sdk.sh --release` builds independent apps, tests image exchange, nested presentation, multiple windows, popup teardown and clipboard. Notes and XKB tests are conditional on system xkbcommon and Brazilian layout data.
- `tests/native.sh --release` covers a libc-only endpoint and independent C peers. The main verifier also passes SDK_SERVER and SDK_CLIENT for cross-backend coverage.
- `tests/compositor.sh --release` runs under a 64-descriptor ceiling. See [compositor coverage](COMPOSITOR.md).
- `tests/egl.sh --release --headless --dmabuf` and `tests/gpu.sh --release` are separate hardware-dependent checks. `tests/devtools.sh --headless --templates` exercises the CLI, redaction, live doctor and six project templates. `tests/scanner.sh --corpus` adds a generated bitfield consumer.
- `tests/asan.sh` instruments the combined consumer, compositor and clipboard with AddressSanitizer and enables leak detection.
- [Performance](PERFORMANCE.md) includes the 100-client barrier, reconnects, RSS, CPU, allocation, pacing and SHM experiments. Timings are measurements, not CI thresholds.

## Run the suite

In addition to the [quick start requirements](../README.md#quick-start), install Git, a C compiler and `wayland-scanner`. Run from the project root.

```sh
tests/verify.sh
BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release
scripts/test-distribution.sh
```

The verifier builds a fresh scanner and compares generated metadata with the system scanner. It checks both packages as Git dependencies and runs independent C peers on private sockets. The release profile also compiles and runs the programs in the [echo guide](ECHO.md).

Use `--headless` for an isolated Cage session or `--weston` for an isolated Weston session. GitHub Actions runs the Weston check in the release profile. `--live` queries your current Wayland registry. Use `PROFILE_ALLOC=1` to profile allocations in the multi-client test.

## Test a client against the SDK server

The release suite builds a small xdg-shell peer and runs the bundled window against it. To substitute an external SHM client, put `--shm-client` last followed by its command and arguments. The probe waits for an acknowledged configure, reads a nonblank toplevel buffer of up to 4096 × 4096 pixels, sends release and close, then waits for the client to disconnect. It runs with a private socket, a seat with zero input capabilities and a single output. Coverage is limited to the first frame and shutdown.

```sh
tests/verify.sh --release --shm-client foot --config=/dev/null --log-no-syslog \
    --hold --window-size-pixels=640x360 /usr/bin/printf blood-wayland
tests/verify.sh --release --shm-client /path/to/libwayland-blood/build/examples/window
```

## Interoperability with bwl

The cross-test builds both roles from [ribelo/bwl](https://github.com/ribelo/bwl) at commit `61fefe7` and exchanges windows with the SDK client and server over private sockets. CI fetches the pinned commit. For a local run, pass a checkout containing that revision or use `--fetch`.

```sh
tests/interop.sh /path/to/bwl
tests/interop.sh --fetch
tests/interop.sh --current --fetch
tests/interop.sh --v015 --fetch
```

## Sustained traffic

The [stability workflow](../.github/workflows/stability.yml) runs manually
or on selected core changes under `validation/**`. It checks out the event SHA and runs `tests/bench.sh soak` with four clients for
7,200 seconds. The command has a 135-minute deadline inside a 165-minute
job. For a short local check, use a fresh log directory.

```sh
logs=$(mktemp -d)
STRESS_LOG_DIR="$logs" STRESS_SECONDS=3 STRESS_CLIENTS=4 tests/bench.sh soak
cat "$logs/samples.tsv" "$logs/final.tsv"
```

`samples.tsv` records the first completed group after warmup, progress
every 15 seconds and the last group. `final.tsv` appears only after the
duration and resource checks pass. The workflow also saves the console
log and a result with the revision, exit code when available and status
(`success`, `failed` or `interrupted`). It attempts the upload on failure
and cancellation. Losing the runner can prevent the upload. A partial log
alone cannot establish a pass.

Run `tests/bench.sh stress` to keep a single private server alive through successive groups of eight clients for two minutes. Every client checks 1,024 warmup and 8,192 timed echoes, then reconnects through a new process. The test samples server RSS and open descriptors between groups. It fails on a client error, server exit, more than one extra group's worth of descriptors or more than 4 MiB of final RSS growth. For a five-minute run, use `STRESS_SECONDS=300 STRESS_CLIENTS=8 tests/bench.sh stress`. Use a separate sanitizer pass for leak detection.

## Benchmark

For the isolated client ABI and interleaved RC1 comparison, see the
[Desktop Bridge measurements](PERFORMANCE.md#desktop-bridge-client-abi).

Run `tests/compare.sh` to measure all four combinations of Blood and C clients and servers. Each pair exchanges 1,024 warmup requests and 8,192 timed requests over a private socket. The client checks each reply. The script reports the minimum, median and maximum time per echo across seven runs for batches of one and 32.

Compare runs on the same hardware under similar load. These timings measure protocol overhead and scheduling. Rendering runs outside this benchmark.

Run `BENCH_CPU=8 tests/bench.sh shm` on an available CPU to compare row reads, contiguous reads and double buffering with full 1080p and 4K frames. [Typed echo and SHM measurements](perf/2026-12-27.md)

### libwayland-blood and C reference peers

Pass a local checkout containing [libwayland-blood at 62082a1](https://github.com/spinualexandru/libwayland-blood/tree/62082a193da23414ef19616a7362713cb2c8ba13). The script extracts the pinned sources into a temporary workspace, fetches the port's locked XML package and uses its scanner for both sides of the [echo protocol](../tests/echo.xml). The first run may need network access. Both [the port adapter](../tests/libwayland-blood/main_tests.blood) and [the SDK client](../tests/bench/main.blood) use generated typed calls and decoders. The output labels are `Port`, `Blood` and `C`.

Use Blood 0.0.23, an available CPU and a new TSV path. With 27 rounds each of the nine combinations starts the rotation three times.

```sh
BLOOD_NO_VERDICT_CACHE=1 BENCH_ROUNDS=27 BENCH_TSV=/tmp/port-echo.tsv \
    taskset -c 8 tests/compare.sh --libwayland-blood /path/to/libwayland-blood
```

### Bloodland and C reference peers

For a three-way comparison, start with a local checkout of [Bloodland](https://tangled.org/rockorager.dev/bloodland) containing commit `accc40d`. The script reads that commit through Git, regenerates the scanner's Blood XML dependency lock for 0.0.23 in a temporary copy and omits the upstream test-only dependency. The first run may need network access to resolve the scanner package. It generates all three peers from the same core XML and [echo protocol](../tests/echo.xml). The [Bloodland adapter](../tests/bloodland/main.blood) implements the same checks and timing boundaries.

Choose an available CPU and a new TSV file. Each row records elapsed nanoseconds for 8,192 checked replies. The script rotates all nine client/server pairs, prints medians and accepts a positive odd `BENCH_ROUNDS`. [Methods and results](perf/2026-12-26-v0.1.2.md)

```sh
BENCH_ROUNDS=27 BENCH_TSV=/tmp/echo.tsv taskset -c 8 tests/compare.sh --bloodland /path/to/bloodland
```

`tests/bench.sh echo` runs the comparison above and `tests/bench.sh scanner` times generation over the installed protocol corpus. `tests/bench.sh scale` varies idle clients and live proxies and reports timing, allocation counters and RSS. `tests/bench.sh alloc` profiles the one-client workload with Blood's allocation profiler. Set `BENCH_CPU` to an available logical CPU to pin the measurements. See the [original baseline](perf/2026-12-26.md), [v0.1.1 comparison](perf/2026-12-26-v0.1.1.md) and [dispatch measurements](perf/2026-12-26-dispatch.md).

## Local documentation

Run `scripts/api.sh > /tmp/sdk-api.md` with the pinned compiler and compare
with [API.md](API.md). Run `python3 tests/site.py` to check the site,
guide links, screenshots and the hello source. Generate the website in
a new directory with `python3 scripts/build-site.py /tmp/blood-site`.
This also generates llms.txt and llms-full.txt. The main development index
uses the local checkout. Versioned indexes read the named Git tag.
These commands never publish the site or update a remote index.
