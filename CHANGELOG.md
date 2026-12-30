# Changelog

Format based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [the release policy](docs/VERSIONING.md): 0.x during the Blood 0.x series, 1.0 after Blood 1.0 and an API stability review.

## Unreleased

- Use the existing hardware test runner for the GLES window and NV12
  checks. Both now receive typed EGL services from the runner. See the
  [new build command](docs/EXTERNAL-RENDERER.md#present-a-buffer-from-blood).

## [0.1.8] - 2026-12-30 · GPU & Diagnostics

- Import [two-plane linear NV12](docs/EGL.md#nv12-and-drm-syncobj-timelines)
  on GLES. Add optional DRM syncobj timelines with 64-bit acquire and
  release points and native GPU fence import.
- Refresh the [six-way echo benchmark](docs/PERFORMANCE.md) on Blood 0.0.28.
- Diagnose first-window failures with [bwl diagnose](docs/DIAGNOSE.md)
  and reproduce a [missing XDG acknowledgment](docs/FIRST-WINDOW.md).
- Borrow checked libwayland display and surface handles, prepare frames
  for an external renderer and [verify Vulkan presentation](docs/EXTERNAL-RENDERER.md)
  with five frames on a private compositor.
- Present caller-owned buffers with `App.present_buffer`. The optional
  [hardware check](examples/headless-gpu.sh) checks six Vulkan and OpenGL ES
  frames via DMA-BUF, including every RGB pixel on the private output.
- Ignore repeated preferred scale events while preserving initial configure
  and scale-only resize notifications.
- Pin the development workspace to Blood 0.0.28 and retain 0.0.26 in CI.

## [0.1.7] - 2026-12-29 · Headless Checks

- Precompute callback argument layouts for the standard `wlgen` and `wlserver` transport and collect received arguments in batches.
- Generate an `AGENTS.md` with the app template and verify the consumer's first window with [`bwl test --locked --headless --json`](docs/DEVTOOLS.md#verify-your-first-window).
- Include the [paired benchmark](docs/PERFORMANCE.md) against 0.1.6. The standard SDK's median time per reply with 32 requests in flight fell from 1.397 to 1.293 µs.

## [0.1.6] - 2026-12-29 · Desktop Bridge

- Refresh the [agent skill](skills/blood-wayland/SKILL.md), [desktop recording](docs/showcase/desktop.gif) and [cross-library comparison](docs/INTEROP.md). Keep the 0.1.5 comparison pins available with `--v015`.
- Run the [two-window UI example](docs/UI-ADAPTER.md) on a private compositor. Exercise keyboard and pointer input, optional ABNT2 composition, independent state, resizing, explicit fractional scales and migration on power-off.
- Compare the [experimental client ABI](docs/CLIENT-ABI.md) with Wayland 1.26.0 using a single C executable, including three commits of a shared 2 × 2 buffer. Exercise 40 client exports, including descriptor adoption, default queue dispatch, callback cancellation and proxy metadata. Keep all ABI experiments isolated from the system.
- Add [simulated 60 and 120 Hz output tests](docs/VIRTUAL-OUTPUTS.md), a [windowless observer](examples/windowless-observer/) pinned to 0.1.5 and a manual [stability workflow](docs/TESTING.md#sustained-traffic).
- Wait for the parent configure before serving nested desktop clients. End a move or resize when unplugging an output forces the window to migrate.

## [0.1.5] - 2026-12-28 · Native Performance

- Add independent byte-budgeted reads and writes, with progress counts and descriptor queue sizes.
- Add a native-only window build, reusable SHM, fractional scaling and committed viewport state. Test five frames from two clients on one headless compositor.
- Add an optional [native XDG window](docs/NATIVE.md#experimental-native-window) with SHM snapshots, resize and frame pacing.
- Send bytes directly when no descriptors are queued. Add explicit blocking refill for trusted peers with an external deadline. Existing timed dispatch keeps its deadline.
- Accept borrowed slices in client and server sends. Reuse dispatch storage in the compositor and example echo server.
- Track damage per swapchain slot. Add optional read-only mappings for trusted fixed-size sealed pools.
- Add [virtual outputs, private protocol grants and desktop controls](docs/COMPOSITOR.md#virtual-outputs-and-private-controls), including interactive move and resize.
- Add the [six-way comparison](docs/PERFORMANCE.md), dynamic-library compatibility checks and a two-hour soak preset. Update the workspace to Blood 0.0.26. Retain the 0.0.23 and 0.0.25 CI jobs.
- Add [isolated experiments](docs/EXPERIMENTS.md) for the official ui engine and the four libwayland-egl window exports. Track frame demand and presentation per virtual output.

### Fixed

- Refresh the full image when switching swapchains or returning from a manual attachment.
- Retire frame callbacks cancelled during surface destruction without relaxing sync callback checks.
- Keep a connection alive if the client destroys a new power control in the same batch. Suspend redraw requests on sleeping outputs.
- Keep transient children above their parent. Transfer pointer focus to the compositor during interactive move and resize.
- Accept the 0.1.5 sample folder directly in `benchmarks/report.py`.

## [0.1.4] - 2026-12-28

### Added

- Workspace activation and Panel switching, foreign window enumeration, dialog hints, toplevel tags and pointer gesture forwarding. Access to cross-client information and control is opt-in.
- Optional [security context broker](docs/EXTENSIONS.md), reusable native wire arguments, checked packed messages and [current peer interoperability](docs/INTEROP.md).
- Optional [application and input packages](docs/APPS.md), software canvas, XKB integration and ten examples, including a nested desktop.
- Experimental [wlcompositor](docs/COMPOSITOR.md) with policy hooks, XDG and layer roles, transactional subsurfaces, scene rendering, seat focus and core clipboard selection.
- Optional [GLES renderer, DMA-BUF and sync_file tests](docs/EGL.md). Measured [SHM and presentation](docs/PERFORMANCE.md) separately.
- [bwl](docs/DEVTOOLS.md), six starter templates, redacted JSON probe and [second-generation scanner](docs/SCANNER.md) with selection, schema diagnostics, compatibility checks and incremental generation.
- [wlnative](docs/NATIVE.md) experimental wire transport. Mixed and independent peers exercise both roles.

### Changed

- Opt-in reusable dispatch, fixed argument arrays, quotas, monotonic trace times, nonblocking transfer pipes and polling of external descriptors.
- Sealed mapped SHM reuse and checked buffer damage inherited from post-0.1.3 main. See [migration](docs/MIGRATION.md) for changed validation and regeneration.
- Release checks cover Blood 0.0.23 and 0.0.25 in separate copies. The default compiler pin is unchanged.

## [0.1.3] - 2026-12-27

- Generate client bind helpers with a minimum version and a ceiling. Add timed dispatch and roundtrips on dedicated queues.
- Add single-image uploads and double or triple buffering on the client. Track pools and buffers in dispatch order on the server and copy rectangular regions in five packed formats.
- Add opt-in, bounded protocol traces on both sides. Each entry records message metadata and the count of transferred descriptors.
- Reuse callback storage across batches and validate the target interface during marshalling. Typed generation rejects messages exceeding libwayland's 20 wire slots.
- Add an external SHM client probe and a [repeatable comparison with libwayland-blood](docs/perf/2026-12-27.md) using generated Blood bindings on both sides.

## [0.1.2] - 2026-12-26

### Added

- Run the private window demo with `./examples/window.sh --blood`. The demo and the assembler build the scanner automatically.
- Generate an editable example with the Git revisions and callback grants filled in using `scripts/export-local-git.sh --example`.
- Exercise `viewporter` and `fractional-scale-v1` together on a private surface, including a 125% preferred scale and fractional source coordinates.
- Add a sustained multi-client check, a [three-way benchmark](docs/perf/2026-12-26-v0.1.2.md) against C and Bloodland, and a [Mar Morto resize capture](docs/COOKBOOK.md#consume-the-sdk-from-a-compositor).

### Changed

- Index connected clients on the server and resolve argument types when opening each connection.
- Reuse temporary send buffers, allocate incoming data in batches and use fixed arrays for typed calls. Returned events still own their data.
- Generate bindings from borrowed XML tag slices and skip copying description text.

### Fixed

- Keep responding to compositor pings while the window example waits for its final buffer release.
- Discard pending server-created proxies and descriptors when closing a connection that can still dispatch its native queues.
- Export Git packages in the object format supported by Blood 0.0.23, including when the caller defaults to SHA-256 Git repositories.
- Isolate the compiler stores used by temporary workspaces and fix running the scale and allocation benchmarks together.

## [0.1.1] - 2026-12-26

### Added

- CI coverage for a Weston headless window with Pixman and for window interoperability in both directions with bwl at a pinned revision.
- Benchmarks for live client and proxy counts, request and reply allocations, and proxy creation and destruction. [v0.1.1 measurements](docs/perf/2026-12-26-v0.1.1.md)
- A Mar Morto case study in the [cookbook](docs/COOKBOOK.md#consume-the-sdk-from-a-compositor).

### Changed

- Client dispatch uses an index for live proxies and reuses vacant slots. Message encoding and decoding allocate less memory.

### Fixed

- The window example destroys its surface before waiting for the compositor to release its final SHM buffer. The C peer exercises this release order.

## [0.1.0] - 2026-12-26

First public developer preview.

### Added

- Blood scanner for Wayland protocol XML with raw, `--client` and `--server` modes, cross-file enum and interface catalog, and deterministic output. Verified against `wayland-scanner` for 60 XML files, 191 interfaces, 928 messages and 59 notices.
- Typed outgoing calls and typed decoders for incoming client events and server requests, with version, argument shape, object interface, client ownership and descriptor-slot checks. Low-level ABI builders and decoders remain available.
- `wlgen` client package: registry and bind, generation-checked proxies, version negotiation, native queues, external poll integration (`prepare_read`, `flush`, `read_events`, `cancel_read`, `dispatch_pending`), protocol error details, descriptors and checked SHM helpers.
- `wlserver` server package: multiple clients, socket pairs, automatic socket naming, globals, private per-client globals, peer credentials, protocol errors, timer/signal/fd sources and resource generations. Each package links system libwayland directly and ships zero C sources.
- Shared memory helpers for XRGB8888 and ARGB8888 buffers, and `linux-dmabuf-v1` v4 feedback format tables with sealed server descriptors and tranche index resolution.
- Local Git distribution with reproducible revisions and pinned consumer manifests; examples for a headless xdg-shell window, echo client/server, registry inspection and a poll loop.
- Verification suite with independent C reference peers, multi-client fault isolation, 10,000 bind/destroy cycles, 128 reconnects under a low descriptor limit, AddressSanitizer runs and an optional interoperability test against bwl.
- Reproducible GitHub Actions CI in a disposable Fedora 45 container.

### Compatibility

- Tested on Fedora Linux x86-64, Blood 0.0.23, libwayland-client/server 1.26.0, wayland-protocols 1.50. See [TESTING](docs/TESTING.md).
- API is a 0.x preview and may change between minor releases.

[0.1.7]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.7
[0.1.6]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.6
[0.1.5]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.5
[0.1.4]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.4
[0.1.3]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.3
[0.1.2]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.2
[0.1.1]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.1
[0.1.0]: https://github.com/Levi1Queda/blood-wayland/releases/tag/v0.1.0
