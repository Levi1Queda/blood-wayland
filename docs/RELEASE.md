# Release verification

The scanner and package templates use version 0.1.8. Keep the SDK and each generated package pinned to their own revisions.

## 0.1.8 GPU & Diagnostics

The release refreshes the desktop GIF and Notes captures with Wpet at
`4cc238b`. The site check passed six pages and 30 indexed guides.

Local Fedora Linux x86-64 run on 2026-12-30 with Blood 0.0.28
(`de7e0ab5`), libwayland 1.26.0 and wayland-protocols 1.50.

- Separate development workspaces passed `tests/verify.sh` on the
  0.0.26 baseline and the 0.0.28 candidate, including scanner and external
  consumers. All six project templates passed on 0.0.28.
  The window SDK peer reproduced a duplicate resize before the
  fix and passed with two identical preferred scales after the fix.
- The 0.0.28 release suite passed with `ALL_PROTOCOLS=1`,
  `BLOOD_NO_VERDICT_CACHE=1` and `BLOOD_RT_SCRUB=1`. It reported
  71 unit test executions and matched 64 XML files, 202 interfaces,
  1,003 messages and 63 notices in three modes. The window peer passed
  with both the SDK swapchain and caller-owned buffers on 0.0.28 and
  0.0.23. The GPU examples also passed check and lint on 0.0.23.
- [Vulkan WSI](EXTERNAL-RENDERER.md) passed with lavapipe and LLVM 23.1.6.
  Five frames used three swapchain extents with one Wayland surface.
- `examples/headless-gpu.sh` passed on an integrated AMD Radeon Renoir
  with Mesa 26.3.2, Cage 0.3.1 and grim 1.5.0. Vulkan (RADV) and GLES
  (radeonsi) each presented three DMA-BUF frames to a 1280 × 720 output. All 5,529,600
  output pixels matched. A separate lavapipe-only run rejected hardware mode.
  With a fixed 1280 × 720 viewport the Vulkan client drove swapchain
  extents of 1600 × 900, 1920 × 1080 and 1280 × 720. The software run
  exercised compositor-issued preferred scales. SGL, direct scanout
  and other GPUs remain untested.
- `tests/gpu.sh` verified 230,400 bytes and both acquire and release
  sync_file fences on the same AMD device in a separate EGL transport test.
- The optional [NV12 and syncobj integration](EGL.md#nv12-and-drm-syncobj-timelines)
  passed with `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 tests/planes.sh --release`
  on Linux 7.3.11. The Radeon sampled two padded DMA-BUF planes and all
  8,192 pixels matched within the channel tolerances. The client waited
  on a release point driven by an EGL native fence. The three offline
  checks also passed with Blood 0.0.23.
- The [updated peer series](PERFORMANCE.md) included nine rounds,
  648 echo samples and six passing shared-library window pairings.
- Both private first-window cases matched. `bwl diagnose --headless`
  reached frame.done with foot under Cage. The Weston checks below are
  from the earlier pilot and still need a 0.0.28 run.

## 0.1.8 first-window pilot

Local development run on 2026-12-29, based on 0.1.7 (`7e4f15e`).
Fedora 45 x86-64, Blood 0.0.26 (`9278c48e`), Clang 23.1.8,
Python 3.15.3, libwayland client/server 1.26.0 and wayland-protocols
1.50. Weston 15.0.2 used headless Pixman and kiosk shell from signed
Fedora RPMs extracted in a temporary directory.

- `python3 tests/first_window.py --json` matched [four XDG/SHM
  runs](FIRST-WINDOW.md). The baseline `bwl -C APP test --locked
  --headless --json` passed the template and stopped at `first_frame`
  after removing the XDG ACK in a temporary copy of `window/events.blood`.
- `tests/verify.sh --weston` passed 53 unit test executions and compared
  four XMLs, 33 interfaces, 212 messages and three notices in all three
  modes. `tests/devtools.sh --templates` passed all six templates.
  The pilot client also passed check, lint and a dev build.
- Removing the ACK block in a separate copy failed both valid rows.
  A wrong RGB expectation failed even after `frame.done`. Separate
  blocked and signal-terminated test clients yielded `timeout` and
  `crash` respectively on both runners.

This is a local experiment. Independent CI adoption remains unverified.

### External application pilot

The [standalone diagnostic](DIAGNOSE.md) observed Fedora's GNOME
Calculator 51.1 on GTK 4.24.2. Weston 15.0.2 kiosk shell returned
`xdg_wm_base` error 4 at 640 × 360. With only the height increased to
720 the same binary reached its frame callback. A minimal GTK client
reproduced both outcomes without the relay. Cage 0.3.1 headless with
Pixman completed the first callback for Calculator and foot 1.28.0.
On seatless Weston, foot exited 230 at registry discovery. A direct run
also reported no seats. No upstream report has been sent.

On the same Fedora 45 host with Python 3.15.3 and libwayland 1.26.0,
`tests/diagnose.sh` passed the independent C cases and process controls.
The portable runs used a temporary copy of one Python file and an empty
PATH. For SDK compatibility, `BLOOD_TOOLCHAIN=local tests/verify.sh
--weston` passed 53 unit executions and `BLOOD_TOOLCHAIN=local python3
tests/first_window.py --json` matched all four earlier cases with the
available Blood 0.0.23 (`304e45c1`). This earlier pilot used the 0.0.26 workspace pin.

## 0.1.7 Headless Checks • 2026-12-29

Fedora 45 Linux x86-64, Blood 0.0.26 (9278c48e), Clang 23.1.8,
libwayland 1.26.0 and wayland-protocols 1.50.

- `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh
  --release` passed 71 unit test executions. All three scanner modes
  matched 64 XML files, 202 interfaces, 1,003 messages and 63 notices.
  The run covered Git consumers, C and Blood peers, deadlines, descriptor
  transfers, SHM, SDK examples and nested startup. It used private
  sockets and software rendering on this host.
- The distribution check reproduced both generated Git package revisions
  and built a separate consumer. The site check verified six pages,
  27 guides and the refreshed 0.1.7 desktop capture. The recording
  contains 160 frames at 1280 × 720 and uses Wpet at `4cc238b`.
- `tests/devtools.sh --templates` built all six templates and ran the
  quick start from the generated `AGENTS.md` in a clean app directory.
  The private compositor verified both original and edited pixels,
  keyboard focus, SHM buffer release and close. An incorrect color,
  stale lock, missing prerequisite and absent frame returned specific
  failure messages. The locked builds preserved the lockfile.
- [21 paired rounds](PERFORMANCE.md)
  compared the standard SDK with `v0.1.6`. The median with 32 requests
  in flight fell 7.43% against a 10% target. p95 was 0.66% higher with
  one in flight and 7.54% lower with 32.

## 0.1.6 Desktop Bridge • 2026-12-29

### RC2 baseline

Fedora 45 Linux x86-64, Clang 23.1.8, system Wayland 1.26.0,
wayland-protocols 1.50. The 0.0.25 and 0.0.26 compiler archives matched
the SHA-256 values in CI. Each run used a separate source copy and
`BLOOD_TOOLCHAIN=local`.

- Core development verification passed on Blood 0.0.23, 0.0.25 and 0.0.26.
  The 0.0.23 run exposed a race in the broker fixture. The reconnect now
  waits for the broker to process the previous disconnect before claiming
  the single peer slot. The 0.0.23 and 0.0.25 reruns passed.
- The optimized 0.0.26 suite passed with a cold verdict cache, runtime
  scrubbing, all protocols, both clipboard selections and headless Cage.
  It recorded 73 unit executions including repeats. All three scanner
  modes matched 64 XML files, 202 interfaces, 1,003 messages and 63 notices.
  Both controlled startup paths and the nested desktop passed. All six
  CLI templates built separately. The site check covered 6 pages and 27 guides.
- On 0.0.26, the public signature index matched 0.1.5. Two package exports
  produced identical Git revisions. The combined Git consumer created and
  destroyed a surface. AddressSanitizer passed the multi-client and
  393,216-byte clipboard checks.
- [Desktop Bridge](UI-ADAPTER.md) passed three input tests including real
  ABNT2 composition. The two windows submitted 111 and 3 frames. The counter
  retained its state through 100 resizes, keyboard focus traversal on the
  secondary output and migration when it powered off. Scales are explicit.
  The supported demo stages pinned upstream sources in a temporary workspace.
  Direct external `.Blood` linking passed with Fedora's system Clang.
  A local Clang under the home directory still fails header validation.
- [Client ABI](CLIENT-ABI.md) covered 40 of 86 exports. Each library passed
  100 registry cycles, 300 SHM frames and 100 peer closures with three open
  descriptors before and after. The [EGL fixture](EXPERIMENTS.md#experimental-libwayland-egl-abi)
  passed three Blood tests and four export checks including driver callbacks.
  Both experiments run separately from the default SDK.
- The 30-second four-client run completed 2,464 connections and 22,708,224
  checked replies. Samples showed nine descriptors and 2,436–2,456 KiB RSS.
  The [two-hour run](https://github.com/Levi1Queda/blood-wayland/actions/runs/52508631205)
  targets the standard SDK at 1f47ea0. It excludes the private C prototype.
  The verified artifact recorded 7,200 seconds, 675,988 connections,
  6,229,905,408 checked echoes, 2,404 KiB final RSS and nine final file
  descriptors. All 481 periodic samples matched the log. The core inputs
  were unchanged in RC2. The separate [RC2 matrix](https://github.com/Levi1Queda/blood-wayland/actions/runs/52511620247)
  passed with all three compilers.
- [Hosted verification](https://github.com/Levi1Queda/blood-wayland/actions/runs/52510296421/job/162454102967)
  at 7a09d9b passed on Blood 0.0.26 with Weston 15.0.2, both UI import
  modes and real ABNT2 translation. The private C consumer bound globals,
  checked SHM formats and exercised region and surface lifetime against
  Weston. The [scanner](https://github.com/Levi1Queda/blood-wayland/actions/runs/52510296503)
  reported 88/100 and a clear gate. Later tests added an explicit check
  for prepare-read after callback cancellation.
- [Benchmarks](PERFORMANCE.md#desktop-bridge-client-abi) include 15 rotated
  roundtrip measurements per client and 21 paired echo measurements per
  SDK and batch size. The default and native client/server binaries in
  the paired test were byte-identical to the RC1 builds.

### RC3 documentation and peer refresh

The [README recording](showcase/desktop.gif) uses four real surfaces
and Wpet 4cc238b. The [capture procedure](APPS.md#capture-a-private-desktop)
checks the Notes version against the SDK. The site test also checks the
stored recording and still image digests. The skill's app and Git starter
commands were exercised in fresh directories with Blood 0.0.26.
The example apps passed 19 SDK tests, both nested startup checks and a
private clipboard transfer. Replacing the GIF with the 0.1.4 recording or
changing the Notes version to 0.1.5 failed the site check in isolated copies.

The [new comparison](PERFORMANCE.md#six-way-echo-study-for-016)
includes two six-way series, the window size comparison and all six
shared-library pairings against the updated port. The previous pins also
passed all six pairings under Blood 0.0.23 with `--v015`. These are local
checks. The hosted results above refer to the RC2 baseline.

### Reproduce the main candidate checks

```sh
tests/verify.sh
BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 WL_CLIPBOARD_TEST=1 tests/verify.sh --release --headless
examples/desktop-bridge.sh --headless --verify
tests/client-abi.sh
tests/egl-abi.sh
scripts/test-distribution.sh
tests/devtools.sh --templates
tests/asan.sh
python3 tests/site.py
```

### Earlier development checks with Blood 0.0.23

Local Fedora 45 x86-64, Blood 0.0.23 (304e45c1, store ce5d0f30) with
`BLOOD_TOOLCHAIN=local`, Clang 23.1.8, GCC 16.2.1, libwayland and
wayland-scanner 1.26.0, wayland-protocols 1.50. All displays were private.

- The optimized v0.1.5 desktop produced a 768 × 480 first frame instead
  of 432 × 320 on launch 9. The [controlled parent](../tests/desktop_parent/main.blood)
  detected early registry replies in 5/5 attempts per scenario on that binary.
  After the fix, delayed configure and close before configure passed 20/20
  each. The two-desktop capture passed 20/20 and the 393,216-byte clipboard
  exchange passed 5/5 in separate runs.
- `tests/sdk.sh --release` passed 19 unit tests, check, lint, builds and
  integration checks including both startup paths. The separate run of
  `WL_CLIPBOARD_TEST=1 tests/compositor.sh --dev` passed six unit tests and both selections.
  These counts overlap. The public signature index from `scripts/api.sh`
  matched `v0.1.5:docs/API.md` byte for byte.
- The integrated development checkout passed `tests/verify.sh`, including
  24 scanner tests, 4 XMLs, 33 interfaces, 212 messages and 3 notices in
  all three modes. The same copy passed the two-window UI test with
  `tests/official-ui.sh --compat-0.0.23`. The earlier separate run of
  `scripts/test-distribution.sh` reproduced identical Git revisions across
  two exports. The combined client/server consumer created and destroyed
  a surface in both development and optimized builds.
- Two separate three-second, four-client smoke runs completed. The final
  run recorded 220 connections, 2,027,520 checked echoes, RSS from 2,428
  to 2,464 KiB, nine descriptors and exit code 0. Local simulations
  checked failure, timeout, cancellation and incomplete records.
- The [optional UI adapter](UI-ADAPTER.md) used the 0.0.26 UI sources
  with the 0.0.23 compiler. Two input tests and five optimized runs
  passed. Each run checked 111 frames on A and three on B across 100
  resizes. A deliberately incorrect pixel failed at the expected location.
  The UTF-8 commit was synthetic in this earlier run.
- [Virtual outputs](VIRTUAL-OUTPUTS.md) passed development and optimized
  builds with 1,000 moves, 100 drag cycles, four explicit scales and zero
  idle repaints at 180 simulated deadlines. Unplugging the secondary could
  undo migration on the next pointer motion during both move and resize.
  The regression tests now check both cases and the final resize state.
- [Client ABI](CLIENT-ABI.md) matched the system library for 100 normal
  cycles and 100 peer closures per library. A separate two-cycle run
  reproduced the match. The same C executable loaded each implementation
  in isolation. This earlier version covered 10 of 86 client exports.

## 0.1.5 Native Performance • 2026-12-28

### Regression fixes and three integration experiments

The final local development and optimized suites passed on Blood 0.0.26.
The optimized run counted 73 unit executions including six repeated
compositor cases and two repeated inspector cases, for 65 distinct cases.
The three output modes matched 64 XMLs, 202 interfaces, 1,003 messages
and 63 notices. Both wl-clipboard transfers, the native and libwayland
windows on Cage, and the nested desktop with Wpet rebuilt from 4cc238b
passed. The compatibility run of `tests/verify.sh` also passed on Blood
0.0.23 in a separate temporary copy. Weston and hosted CI were not run
for this pass. The offline site check covered six pages and 24 guides.

```sh
WL_CLIPBOARD_TEST=1 tests/verify.sh
WL_CLIPBOARD_TEST=1 BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 \
    WPET=/absolute/path/to/wpet tests/verify.sh --release --headless
tests/egl-abi.sh
tests/official-ui.sh /path/to/blood
python3 tests/site.py
```

In the local 0.1.5 candidate on 28 December 2026, the following
regressions failed before the fixes and passed afterwards.

- Switching SHM swapchains A → B → A on one surface refreshes both
  changed pixels. The test reads back 11 and 30 through wlserver.
- The independent C window server can destroy the last callback without
  done while delaying release until after a ping. Both close paths pass.
  A native pair verifies surface ID recycling. A bare delete_id on a
  live sync callback remains a protocol error.
- The compositor accepts immediate destruction of a power-control object.
  A powered-off primary no longer keeps requesting frames. Power-on
  refreshes the entire output. Imported children stay above a raised
  parent. Move and resize grabs send leave, consume the interaction
  and re-evaluate focus on final release.
- `python3 benchmarks/report.py docs/perf/0.1.5` produces 33 lines.
  The 54 historical and 33 current lines together matched the default
  output byte for byte. These are archived samples, not new timings.

[Integration experiments](EXPERIMENTS.md) ran on Fedora 45 Linux x86-64
using Blood 0.0.26 (9278c48e), libwayland 1.26.0 and wayland-protocols 1.50.
The official ui engine from commit 5e39bf1 received pointer input
and changed the projected layout in two 300 × 150 frames. The test
uses local workspace members and a fixed-size button. The default SDK
has no dependency on the official UI. The experimental EGL window ABI
matched four exports and the system trace in the C fixture. The output
scheduler passed independent refresh and spanning-window checks. These
results cover software composition and simulated driver callbacks only.

`tests/asan.sh` passed the multi-client checks including alternate
swapchains and a 393,216-byte clipboard round trip with leak detection.
The 0.0.26 CI definition includes the EGL ABI test and runs the official
UI fixture on manual dispatch. See the [CI runs](https://github.com/Levi1Queda/blood-wayland/actions/workflows/ci.yml) for hosted results.

### Partial stability run

The four-client echo test started at 20:09 Recife time with Blood 0.0.26
on CPU 0. Its [150 samples](perf/0.1.5/soak-partial-2235s.tsv) cover
37 minutes and 15 seconds, 135,504 connections and 1,248,804,864 checked
replies. Between waves the server had nine open descriptors and
2,436–2,440 KiB RSS. The log ends without a final summary or exit status.
The two-hour target remains unverified. These counts exclude earlier runs.

### Compiler update

The workspace now pins [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26)
(9278c48e, store 33f2e756). The official Linux x86-64 archive matched
SHA-256 `48d8559540831112ae35d5699db990eec5176566eee8e3ac29505fd34e62c1e6`.

Separate temporary copies on Fedora 45 x86-64 passed with 0.0.23
(304e45c1, store ce5d0f30) and 0.0.26. Both ran `tests/verify.sh` and
`BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release`.
Each release run passed 69 unit executions including six repeated compositor
cases, for 63 distinct cases. All three generation modes matched 64 XML
files, 202 interfaces, 1,003 messages and 63 notices. Checks included lint,
scanner builds, external Git clients and servers, the combined consumer,
private SHM windows and the nested compositor. On 0.0.26 all six CLI
templates and reproducible Git distribution also passed. No new hardware,
Cage, Weston or comparative timing runs were made for the compiler update.

### Earlier verification on 0.0.23

Local Fedora 45 x86-64, Blood 0.0.23 (304e45c1), GCC 16.2.1,
libwayland and wayland-scanner 1.26.0, wayland-protocols 1.50.
The following results predate the compiler update. No tag, hosted CI or publication.

- `WL_CLIPBOARD_TEST=1 tests/verify.sh` and the full release command
  below passed. The release run executed 71 unit cases including eight
  repeated compositor/inspector tests, for 63 distinct cases. The private
  probe received a 636 × 320 frame from foot 1.28.0. Foot reported
  optional globals missing on the minimal probe, including text input
  and fractional scale. The two Git consumers and combined consumer,
  nested desktop, input, inspector and clipboard fixtures passed.
  The complete run included 64 XML files and the native scaling example.

```sh
WL_CLIPBOARD_TEST=1 BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 WPET="$PWD/../Wpet/wpet" \
    tests/verify.sh --release --headless --shm-client foot --config=/dev/null \
    --log-no-syslog --hold --window-size-pixels=640x360 /usr/bin/printf blood-wayland
```

- Expanded the scanner comparison to all four bundled wlr XMLs. With
  `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1` the release
  scanner stage passed 64 XMLs, 202 interfaces, 1,003 messages and 63
  notices. `tests/scanner.sh --corpus` reproduced all three modes twice,
  verified a bitfield consumer and validated the 37-file combined catalog.
- `tests/native.sh --dev` passed 16 native tests and the new optional
  wlwindow native-window peer with two pixel-checked frames.
  `NATIVE_CAGE=1` also exercised client-initiated shutdown on a private
  Cage output with both the low-level client and NativeWindow.
- `tests/compositor.sh --dev` passed six unit cases and the two-client
  protocol integration test, including the 64-FD ceiling. A separate
  run with `WL_CLIPBOARD_TEST=1` transferred synthetic UTF-8 data between
  wl-copy and wl-paste 2.3.0 on the clipboard and primary selection.
- `tests/asan.sh` passed the combined client/server test, sealed-pool
  lifetime checks and 393,216-byte clipboard transfer with leak detection.
- [Six-way echo, dispatch and SHM](PERFORMANCE.md) and [ABI checks](INTEROP.md)
  were measured on development snapshots. All six ABI pairs passed.
  The final echo run collected 648 samples across 36 process pairings.
  The 0.0.23 CI job includes the four-peer transport and ABI checks.
  It has only run locally for this revision.
- Byte-budgeted reads and writes passed all 23 splits of a short echo
  and descriptor delivery with the first byte. A regression check caught
  stale snapshot metadata on descriptor slot reuse. Replacing the full
  slot on adoption fixed it. Clean dev and release runs passed.
- NativeWindow and bwl aa7d38f each submitted five checked frames on
  [one headless compositor](INTEROP.md#native-client-scaling). NativeWindow
  followed preferred scales of 150/120 and 180/120. Both clients completed
  the final 640 × 360 resize. The native-only client executable passed
  the libwayland linkage check.
- The comparison page uses measurements from the archived TSV and
  [five-frame log](perf/0.1.5/windows.log). The local site check covers
  all six pages and 23 guides. The three scale controls worked in Chrome
  at widths of 320, 390 and 1280 CSS pixels. The tagged build and refusal
  on a dirty tree were tested in an isolated repository without a remote.
- All six CLI templates passed `tests/devtools.sh --templates`. Two local
  Git exports gave identical package revisions. Wpet 4cc238b sources
  rebuilt with this SDK in a separate workspace, passed four unit cases
  and presented a 1280 × 720 XDG frame on Cage with Pixman. Cage reported
  missing XWayland and DRM lease support. Neither is used in this test.
  The rebuilt Wpet also presented its 144 × 120 layer alongside two XDG
  clients on a nested 720 × 480 output.
- The original stability run ended during a session interruption. Its
  last sample at 1,080 seconds had 518,381,568 checked replies and nine
  descriptors. Two clients logged wlgen.Error and the runner produced no
  final status. These samples are excluded from the new run.
- The persistent terminal lost its daemon connection without a final
  result. A separate four-client run on CPU 0 started at 16:58 Recife
  time. The user service stopped at 17:06 without a final summary or
  exit status. The [32 partial samples](perf/0.1.5/soak-partial-465s.tsv)
  cover 465 seconds, 28,864 connections and 266,010,624 checked echoes.
  Between waves the server had nine open descriptors and 2,448–2,464 KiB
  RSS. The 7,200-second stability target remains unverified. No runs
  were combined.
- Physical display hotplug, hardware power switching, continuous 60 Hz
  scanout, FreeBSD and a third-party project adopting the SDK remain
  unverified. Blood 0.0.25 results below apply to 0.1.4.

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

## Published releases

[v0.1.3](https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.3) was published from `897236d` with the benchmark report and 594 raw samples. The [tag CI](https://github.com/Levi1Queda/blood-wayland/actions/runs/52104438567) and main CI passed. Blood 0.0.23 passed the uncached release suite with Cage, 22 tests and 60 XMLs (191 interfaces, 928 messages, 59 notices) on Fedora 45 x86-64 with libwayland 1.26.0 and wayland-protocols 1.50. A fresh tag clone reproduced the core + echo + xdg-shell export revisions `a7f19374a4df9021c1817956abd188e647be323e` and `64bf4693f394436e38fb2c5b18e192c3b9213867`. The measurements below precede the manifest bump.

[v0.1.2](https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.2) was published as the latest GitHub Release from the tag at `3644e76`. Its [CI run](https://github.com/Levi1Queda/blood-wayland/actions/runs/52034690035) passed the quick start in a clean checkout, uncached release suite, all 60 XMLs and optimized examples, both bwl directions and the distribution check.

[v0.1.1](https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.1) was published from the tag at `49b1181`. Its [CI run](https://github.com/Levi1Queda/blood-wayland/actions/runs/51991698958) passed the dev and uncached release suites, Weston 15.0.2 with Pixman, both bwl directions at `61fefe7` and the distribution check. The local review changes are recorded under 0.1.2 in the [changelog](../CHANGELOG.md).

[v0.1.0](https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.0) was published from `4d1e232`. The [tag CI](https://github.com/Levi1Queda/blood-wayland/actions/runs/51987174727) passed, and a fresh clone of the tag passed package export, the distribution smoke test and the development suite. GitHub Actions reported the Node 20 deprecation for `actions/checkout` and ran it with Node 24.

## SDK development build after 3644e76 on 2026-12-27

Fedora 45 x86-64, Clang 23.1.8, GCC 16.2.1, libwayland 1.26.0, wayland-protocols 1.50. Blood 0.0.23 (`304e45c1`, store `ce5d0f30`) and the checksum-verified Blood 0.0.25 archive (store `e480e909`, `BLOOD_TOOLCHAIN=local`) used separate compiler caches.

- Each compiler passed the release verifier with `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1`, Weston 15.0.2 with Pixman (640 × 360) and Cage 0.3.1 (1280 × 720). Each passed 22 unit tests (17 scanner, 4 consumer, 1 drawing), check, lint and builds of the Git consumers. All three generation modes matched 60 XMLs, 191 interfaces, 928 messages and 59 notices. Both packages passed check and lint with core and 36 stable/staging extensions.
- The isolated SHM probe received one frame each from foot 1.28.0 (636 × 320), a GTK 4.24.2 label window using Cairo (360 × 220), the SDK example (800 × 480) and libwayland-blood's window (320 × 240). The probe tests configure, buffer reads, release and shutdown. Input, clipboard transfer, GPU presentation and desktop policy are outside the probe.
- A separate dev run with Blood 0.0.23 loaded the client and server libraries built from [libwayland-blood 62082a1](https://github.com/spinualexandru/libwayland-blood/tree/62082a193da23414ef19616a7362713cb2c8ba13) through a process-local `LD_LIBRARY_PATH`. The shared library build required `-fPIC` for native C sources in the temporary checkout. This run included the GTK4 probe. The performance comparison used the original pinned Blood source through `git archive`.
- The multi-client program ran with AddressSanitizer, leak detection and a soft limit of 64 fds. It checked delayed releases, disconnects with outstanding pool buffers, malformed layouts, ownership, version selection, queue barriers and metadata trace overflow. Eight concurrent clients over 60 seconds completed 7,928 connections and 73,064,448 verified echoes after warmup. Between waves the server used 9 fds and 2,528–2,572 KiB RSS.
- The one-command demo, both bwl directions at `61fefe7`, the Mar Morto prototype with both clients, the scale and allocation benchmarks and reproducible Git distribution passed. The core + echo + xdg-shell export produced `127814198f910c8b8ef7e358f95b53f7e0b48360` (client) and `f381b3b6bceaab45c3c91045c63fd298e9c0baa1` (server). [Typed echo and SHM measurements](perf/2026-12-27.md)

## Blood 0.0.25 compatibility on 2026-12-27

Compared separate copies of SDK `3644e76` on Fedora 45 x86-64 with Clang 23.1.8, GCC 16.2.1, libwayland 1.26.0, wayland-protocols 1.50 and Cage 0.3.1. The compilers were Blood 0.0.23 (`304e45c1`, store `ce5d0f30`) and the checksum-verified Blood 0.0.25 release (`427981f` upstream, store `e480e909`). The candidate compiler ran directly from its extracted archive. [Blood 0.0.24 changes](https://github.com/anomalyco/blood/releases/tag/v0.0.24) · [Blood 0.0.25 fixes](https://github.com/anomalyco/blood/releases/tag/v0.0.25)

- Both passed `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release --headless --live` with separate disk-backed caches. They passed 21 unit tests (16 scanner, 4 consumer, 1 drawing). The scanner matched the system scanner for 60 XMLs, 191 interfaces, 928 messages and 59 notices in all three modes. The two compilers generated byte-identical packages for core plus 36 stable and staging XMLs on each side.
- Scanner and consumer checks, lint and release builds passed on both compilers. Private tests covered the cookbook and echo guide, interoperability with C peers, resize, SHM frame release, DMA-BUF format tables and fractional scale. Cage presented a 1280 × 720 frame and closed cleanly. The active Maré session returned 18 registry globals. Weston was unavailable locally.
- With the scanner pinned to 0.0.25 in a temporary copy, the one-command demo and both interoperability directions with bwl `61fefe7` passed. The local Mar Morto prototype verified resize from 640 × 360 to 768 × 432, release and shutdown with the SDK and bwl clients after adjusting its compiler version check in a copy.
- Local Git exports from the candidate reproduced the 0.0.23 revisions listed below, including with a SHA-256 Git default. After `blood pkg lock` and the initial build, the consumer passed `blood --frozen check`, `blood --frozen lint` and `blood --frozen build` and created and destroyed a surface. With 0.0.25, `--frozen` enforces the lockfile and offline resolution. Consumer CI can use it after fetching the locked packages.
- The scanner's `blood rewrite --to 0.0.24 --from 0.0.23` preview proposed only the manifest pin. The SDK compiled and ran on 0.0.25 with its Blood source as-is. A pin bump also needs the new archive checksum and a CI version check compatible with the 0.0.25 version string.
- Cold `blood check` time was effectively flat between 0.0.23 and 0.0.25. The median went from 2.435 to 2.410 seconds for the client and from 2.570 to 2.565 seconds for the server. Each sample used byte-identical core + 36 protocol packages, a fresh disk-backed compiler cache and logical CPU 8 on a Ryzen 5 PRO 4650U. Six runs per compiler per package alternated compiler order. Runtime throughput was outside this measurement. The encoder already borrows text and copies directly into native scratch space. The zero-copy `std.text.into_bytes` API serves callers converting an owned string into a byte vector.
- A follow-up on 2026-12-27 ran the full release suite with `BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release --weston` on both compilers in separate copies. Each run passed 21 tests and matched the same 60 XMLs, 191 interfaces, 928 messages and 59 notices. Weston 15.0.2 (`15.0.2-1.fc45` RPMs from Fedora), with its headless backend, Pixman and kiosk shell, presented a 640 × 360 XRGB8888 frame and completed buffer release and window shutdown on both builds. Weston ran from signed RPMs extracted into a temporary directory. The README quick start also passed with Blood 0.0.25 on `PATH`, `BLOOD_TOOLCHAIN=local` and the original 0.0.23 scanner pin. [Fedora Weston package](https://packages.fedoraproject.org/pkgs/weston/weston/)

## 0.1.2 candidate verification on 2026-12-26

The local candidate passed uncached release verification with `BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1` and Cage. A separate development run built the Git consumers with AddressSanitizer and leak detection. Both exercised the viewporter and fractional-scale protocols on one surface. The full comparison covered 60 XMLs, 191 interfaces, 928 messages and 59 notices. The test host ran Fedora 45 x86-64, Blood 0.0.23 (`304e45c1`), libwayland 1.26.0, wayland-protocols 1.50 and Cage 0.3.1. Weston coverage comes from the preceding tag.

The quick start and starter ran from a clean local clone. Mar Morto exercised the SDK and bwl clients, with both SHM frames captured from the SDK client. The five-minute test completed 36,856 connections and 339,664,896 checked echoes. The balanced 27-round test measured 12.0% more time per checked reply than C at batch 32. The initial 11 rounds measured 16.2%. [Performance report](perf/2026-12-26-v0.1.2.md)

## Local performance work after `v0.1.1`

- On Fedora 45 x86-64 with Blood 0.0.23 (`304e45c1`), libwayland 1.26.0 and wayland-protocols 1.50, the development pass instrumented the Git consumers with AddressSanitizer and leak detection. It passed, including the stale-client checks, two-string output geometry, 128 reconnects under a 64-fd limit and 10,000 object reuse cycles.
- The uncached release pass with `BLOOD_RT_SCRUB=1`, `ALL_PROTOCOLS=1` and `--headless` passed 21 unit tests, 60 XMLs, 191 interfaces, 928 messages and 59 notices. Both packages passed check and lint with core and 36 stable/staging files. The old and new scanners produced identical raw output and matching public declarations in both typed modes. The scanner and templates should come from the same revision.
- Cage 0.3.1 with Pixman, private C peers, both bwl directions at `61fefe7`, reproducible Git export and the cookbook and echo examples passed. A temporary copy of the Mar Morto consumer used the local SDK exports and passed resize and shutdown with the SDK and bwl clients. Weston coverage is from the published tag.
- [Dispatch measurements and raw samples](perf/2026-12-26-dispatch.md) compare the published tag to the local build. Separate local probes used 11 alternating rounds pinned to logical CPU 8. Typed pointer motion and frame events took 651 and 454 ns per event before and after, with 131,072 checked events in groups of 128. Opening and closing a private server/client pair with a socket pair and peer credential checks took 122 and 79 µs per pair over 1,000 iterations.

## Local review after `v0.1.1`

- Three GPT‑6.2 Sol `high` reviews used the subscription and recorded zero Cloudroom credits. The changes cover queue and window shutdown, compiler store isolation, Git export compatibility, the cookbook and the benchmark harness.
- On Fedora 45 x86-64 with Blood 0.0.23 (`304e45c1`), libwayland 1.26.0, wayland-protocols 1.50, Clang 23.1.8, GCC 16.2.1 and Git 2.98.0, the dev suite with AddressSanitizer and the uncached release suite with `ALL_PROTOCOLS=1` passed. The release pass covered 20 unit tests, 60 XMLs, 191 interfaces, 928 messages and 59 notices. The cookbook peers exchanged `7 hello` and Cage 0.3.1 presented the isolated 1280 × 720 frame. Weston ran in the tag CI.
- In the C window fixture, the compositor sends a ping after surface destruction and releases the buffer after pong. The revised window passes through resize, pixel checks and shutdown. The healthy reconnect case also closes 128 clients after reading a server-created proxy and descriptor into a native queue. Leak detection reported 128 leaked proxies with the tag code and zero after the fix. A fatal libwayland connection error can still prevent native dispatch during teardown.
- Both bwl directions and the local Git distribution smoke test passed with a caller-specified `BLOOD_DB` and a SHA-256 Git default. The exporter created SHA-1 package repositories. The revision comparison completed 168 echo and 126 scale samples. `tests/bench.sh scale alloc` completed both sections.

## Tested on 2026-12-26

Fedora Linux x86-64, Blood 0.0.23 (`304e45c1`), libwayland-client and libwayland-server 1.26.0, wayland-protocols 1.50. The native code assumes little-endian x86-64 layouts. The client now uses poll and libwayland’s prepare/read/cancel API. The server uses `wl_client_set_user_data` and `wl_resource_get_interface`. Older library versions remain unverified.

- **Generation** — 60 XML files including core and the private echo fixture. All three output modes matched wayland-scanner for 191 interface declarations, 928 messages and 59 copyright notices. The comparison includes signatures, opcodes and interface references for each argument. See [the compatibility and performance report](LIBWAYLAND.md). The client and server packages each passed check and lint with core plus all 36 installed stable and staging files. Unstable protocols were checked separately as raw bindings because some reuse interface names. Live protocol coverage is smaller.
- **Packaging** — five applications consumed freshly assembled packages from temporary Git repositories with pinned revisions. Each package reported zero C sources and one system library. The multi-client application imported both packages. Verification compiles the three cookbook programs, runs its echo pair and runs the separate echo guide in the optimized profile.
- **Client** — the C reference server exercised echo v1 and v2, text, object, array and descriptor transfer, global removal, an event-created object and a stalled peer. The client and server rejected messages over 4096 bytes locally and successfully exchanged messages at the limit over the same connection. A missing display failed as expected. The latest run used only private sockets. Typed decoders reject malformed events, wrong interfaces, foreign handles and expired snapshots.
- **Server** — two C clients shared a display via inherited sockets. Invalid UTF-8 disconnected one peer while the other completed an echo and descriptor transfer. Two Blood clients connected through a private display name. Tests rejected cross-client references and exercised 10,000 bind and destroy cycles on one connection, checking that stale handles could never destroy the next resource. They also covered automatic destruction, withdrawal of a global, live bindings and shutdown. The echo server handled a source object destroyed in the same batch as the transfer. AddressSanitizer with leak detection reported no findings in the review runs of the multi-client and echo tests. Typed request decoders check argument shapes, object interfaces and client ownership. Peak memory and sustained resource pressure remain unmeasured.
- **DMA-BUF** — a linux-dmabuf v4 feedback exchange over a private socket checked format table encoding, indices, file seals on the received descriptor and client reads, including size limits, short reads and out-of-range indices. GPU import and rendering are outside the SDK.
- **Window** — Blood server and Blood client completed configure, acknowledgment, a 640×360 XRGB8888 frame, release and close. A C server requested 320×180 and 641×361, verified pixels and delayed buffer releases. Against bwl at 61fefe7, its compositor resized and captured our client window, and our headless server accepted a bwl client frame. Cage with Pixman displayed one isolated 1280×720 frame. No real desktop window was used.

## Compatibility matrix

| Environment | Checked | Limits |
| --- | --- | --- |
| Fedora 45 x86-64, Blood 0.0.23, Clang 23.1.8, GCC 16.2.1 | Direct FFI, separate and combined Git consumers | Other architectures and compilers unverified |
| C reference peers, Wayland 1.26.0 | Echo v1/v2, object and fd transfer, resize, errors, stalled peer | Private sockets |
| Blood peers | External poll, two custom queues, cancellation, full socket recovery, checked SHM, typed decoders, DMA-BUF format tables, timer, SIGUSR1, fd watch, credentials, private global and fatal resource error | Single reader per connection |
| [bwl 61fefe7 and 8cb28ae247](INTEROP.md) | SDK client on bwl resized and presented a captured frame. The bwl client on the SDK server mapped, presented and closed. | Buffered SHM |
| Cage 0.3.1 with Pixman | One headless XRGB8888 frame at 1280×720 and release | Private headless session |
| Weston 15.0.2 with Pixman | Tag CI window at 640 × 360, frame and shutdown | Private headless session |
| Mutter, KWin | Pending | Unverified |

[Blood 0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23) was the latest official release checked on 2026-12-26. No compiler migration was needed. The development suite also ran with Clang AddressSanitizer and leak detection. No findings were reported. The multi-client test closes 128 connections with unread descriptors on native queues under a soft limit of 64 open files.

**Migration.** Regenerate both packages and update [server callback grants](DISTRIBUTION.md). Exhaustive server event matches need a `.Ready` case. The [typed wrappers and decoders](BINDINGS.md) supplement the existing low-level calls. Catalog assembly now rejects unresolved enum references. Check [queue lifetimes](LOOP.md) and [signal mask ownership](SERVER.md) before integrating an external loop.

**CI.** The workflow runs the dev suite, the uncached release suite with `ALL_PROTOCOLS=1`, and the local Git distribution check in a disposable Fedora 45 container on GitHub Actions. It installs Blood and the Wayland packages inside the container.

**License.** The SDK uses [MIT](../LICENSE). The distribution test compares the committed license in both packages against the original. Protocol notices are checked separately.

**Distribution.** Two exports with core, echo and stable xdg-shell produced the same local Git revisions. A fresh consumer locked, checked, linted, built and exchanged registry data using those exact packages. These IDs identify the test exports only.

- `wlgen` — `401d5860b39bb1bf2705977b528a6e80b419e363`
- `wlserver` — `2f0a8109830b453dc9ee279e2d86fa5deecffc96`

## Reproduce

Run from the project root. The first two commands require no desktop. They build a fresh scanner, check the generated bindings and run the reference peers. The optimized pass bypasses cached verdicts.

```sh
tests/verify.sh
BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release
scripts/test-distribution.sh
tests/interop.sh /path/to/bwl
```

Append `--headless` for an isolated Cage run or `--weston` for Weston. The candidate ran with `--headless` on private sockets. The local suite passes with 21 unit tests (16 scanner, 4 consumer, 1 drawing). Integration tests run separately, and the bwl cross-test accepts a local checkout or `--fetch`.

## Before tagging a preview

- Verify the release candidate in GitHub Actions and check package export from a checkout of the published tag.
- Record any compatibility breaks against the previous preview. Check the latest official Blood release in a separate copy before changing the compiler pin.

## Before promising a stable API

- Extend the Weston check to resize, input and output changes. Report results for each desktop separately.
- Test sustained client churn, descriptor pressure, slow readers and memory use. The server retains withdrawn globals until shutdown. Applications must release received descriptors and enforce their own resource limits.
- Review error reporting, event ordering and version negotiation with independent client and server applications. Custom dynamic `new_id` is outside the supported subset. Registry binding is handled by libwayland. Replies produced by an application can follow the sync barrier for the same batch.
- Verify ABI layouts on each additional target before adding it to the support list. Keep compositor policy and rendering backends in their own projects.
