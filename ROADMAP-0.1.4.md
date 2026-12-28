# 0.1.4 · Desktop Ready

Local development, Linux x86-64. **Not a published release or RC.** Check a
box only after the corresponding gate passes. A partial result belongs in
the evidence log. An XML binding alone does not establish protocol support.

## 1 · Audit and architecture

- [x] Inspect repository history through 56b598d, ABI, scanner, queue, SHM, tests, packaging, site and CI. Compare the v0.1.3 tag separately from main.
- [x] Review Mar Morto, Maré, Wpet and external architectures. Record choices and references in docs/ARCHITECTURE.md.
- [x] Check official release, installed compilers, permissions and AGENTS.md. Preserve 0.0.23 until the complete second-compiler gate passes.
- [x] Baseline clean main on private displays and Cage. Profile v0.1.3 using the same scale fixture.

## 2 · Generation and resources (requires 1)

- [x] Scanner diagnostics, XML docs, enums, flags, semantic checks and conflicts. Verify legacy metadata, invalid fixtures and 60-file corpus.
- [x] Compare versions, report incompatible changes, catalog and select interfaces/protocols including custom XML. Rebuild twice to prove deterministic cached output, lockfile stability and invalidation.
- [x] Assemble independent SDK components with explicit FFI grants. Keep Git client/server consumer working.
- [x] Bound queues and resources, reject malformed sizes, offsets, versions and handles. Exercise disconnect, cancellation, overflow, FD ownership and peer isolation with private fixtures.

## 3 · Windows and input (requires 2)

- [x] Negotiate globals, manage xdg configure/ping/close, resize and multiple windows. Gate on a private client and under 20 lines for hello.
- [x] Verify maximize, minimize and fullscreen request emission, decoration negotiation, cursor shape and missing optional globals. Honoring requests is compositor policy.
- [x] Unit scale and fractional scale, double/triple SHM, frame pacing, damage, deadlines and borrowed FDs. Check resize and release ordering.
- [x] Dynamic seats, keyboard, modifiers, repeat, layout changes, XKB and compose. Check Brazilian ABNT2, dead keys, accents and Unicode.
- [x] Typed pointer, scroll, gestures, touch, constraints, relative movement and hiding. Test logical and physical coordinates and cancellation.
- [x] Clipboard, primary and drop reception, bounded async pipes, IME v3. Verify real transfers, teardown, preedit and invalid edit boundaries.

## 4 · wlcompositor (requires 2, nesting requires 3)

- [x] Clients, pending/cached/committed surfaces and synchronized/desynchronized subsurfaces. Test isolation, limits and invalid role requests.
- [x] Scene, z-order, hit testing, focus, damage, workspaces and seat routing. Test overlap, clipping, transformed outputs and input.
- [x] Toplevels, popups/positioners, layer shell and policy separation. Verify independent clients and Wpet overlay.
- [x] Software headless and nested backends with output abstraction. Verify actual nested application under 300 lines. Evaluate DRM/KMS separately.

## 5 · Graphics (requires 2–4)

- [x] Software rendering, premultiplied alpha, clipping, transforms and damage with reusable storage. Compare exact pixels.
- [x] Optional EGL/GLES, software fallback and presentation-time. Verify rendered pixels and report actual device.
- [x] Single-plane DMA-BUF modifier negotiation, EGL import/export and explicit acquire/release sync_file transfer. Require device evidence and exact pixel comparison.

## 6 · DevTools (requires 2, templates depend on 3–4)

- [x] bwl init/build/generate/add/remove/protocols/validate plus client, server, app, panel and compositor templates. Build in fresh directories.
- [x] doctor/inspect/trace/benchmark/test/version. Verify globals, seat/output details, filtered timed JSON and privacy by default.

## 7 · Experimental native transport (requires 2)

- [x] Framing, wire serialization, alignment, ownership, IDs/delete_id, versions, bounded queues, partial I/O and backpressure. Test invalid and fragmented messages.
- [x] Unix sockets, SCM_RIGHTS, scanner integration and event loop. Run native/client/server permutations against independent libwayland peers. Check linkage.

## 8 · Applications (requires 3–6)

- [x] Paint, Notes, Panel, Viewer and Cube using public APIs. Test behaviors and capture real frames.
- [x] Desktop, Multi Window, Protocol Inspector, Clipboard and Input Monitor. Exercise live events on isolated displays.
- [x] Showcase multiple Blood apps and Wpet together under Blood Desktop. Record a real capture and reproduction commands.

## 9 · Performance and robustness (requires 2–8)

- [x] Profile dispatch, proxy scaling, queue growth, copies and SHM. Compare 0.1.3 and publish raw results. Targets after warmup are −50% allocations and zero in selected paths.
- [x] Run 100 clients, 10M messages and sustained reconnects. Record RSS, CPU, FDs, idle and throughput.
- [x] Measure 1080p/4K, p50/95/99 and presentation where observable. Compare C, libwayland-blood, Bloodland and independent consumers when available.
- [x] Unit, property, regression, concurrency where applicable, interoperability, Git distribution, Cage and Weston. CI and compiler matrix with explicit skips.

## 10 · Documentation and RC (requires 1–9)

- [x] README, changelog, API reference, tutorials, cookbook, migration, architecture, app and compositor guides, performance, troubleshooting, compatibility and protocol status.
- [x] Refresh agent skill, llms indexes, Context7 config and black/red site. Verify generated docs, links and authentic screenshots.
- [x] Full scrubbed release suite for each available compiler in separate copies. Record counts, flags, unsupported paths and remaining blockers in docs/RELEASE.md.
- [x] Review diff and release criteria. Publication, tags and remote updates require separate authorization.

## Release follow-up · 2026-12-28

- [x] Native dispatch. Compare 16 pairings, reject malformed text and invalid lengths, test destructor fallback and failed send rollback. Preserve the default API.
- [x] Optional workspace management and foreign window list. Verify atomic activation, observer quotas, property updates and unmapping. Retain opt-in policy.
- [x] XDG tags and modal hints. Verify duplicate role rejection and parent lifetime.
- [x] Pointer gestures. Route swipe, pinch and hold to focused subscriptions and cancel on replacement or focus loss. Exercise the nested example.
- [x] Security contexts. Verify private grants, listener validation, descriptor cleanup and limits with an independent socket peer.
- [x] Test the current and legacy ribelo/bwl revisions with windows in both directions and report the native and default comparisons separately.
- [ ] Additional protocol coverage. Validate output configuration and power, foreign management, xdg-foreign and privileged data control with independent peers before advertising those protocols.

## Open work before a broader desktop release

- [ ] **Input** (3). Verify dynamic seat removal, integer scale changes above 1×, pointer constraints and multitouch on real devices. Test source-side drag negotiation, invalid transfer payloads and full input-method engine behavior outside private fixtures. Check text shaping and grapheme navigation separately from UTF-8 storage.
- [ ] **Shell and policy** (3–4). Support multiple simultaneous outputs and seats in the desktop, physical device hotplug, interactive move/resize policy, popup grabs and minimization. Exercise a real desktop workload over extended sessions.
- [ ] **Compositor graphics** (4–5). Accept negotiated multi-plane buffers across independent devices and contexts, verify GPU composition, add a DRM/KMS backend and validate hardware presentation. The current output boundary and format/fence APIs are a starting point for Vulkan. No Vulkan backend exists.
- [ ] **Direct scanout** (5). Require plane assignment and no-copy evidence from the device. Current EGL pbuffer snapshots copy to a texture and visible windows use SHM. Treat zero-copy as unproven.
- [ ] **Performance** (9). Separate native allocation and FFI costs, capture hardware cache metrics and run multi-hour soak tests. Reassess full-frame 4K delivery against 16.67 ms. The owned dispatch API still allocates at its previous rate.
- [ ] **Release** (10). Review experimental API stability, run the hosted CI matrix only when authorized and decide RC scope. Publish nothing automatically.

## Evidence log

- 2026-12-27 · Clean archive 56b598d, Blood 0.0.23, tests/verify.sh --headless passed including Cage, private peers and external Git builds. v0.1.3, BENCH_CPU=8 tests/bench.sh scale alloc, 25,088 Blood heap allocations per 8,192 replies. The counter excludes libc.
- Scanner 24/24, 60 XMLs matched twice. Six bwl templates built. Cage registry/trace verified. Dev Git suite, Mar Morto resize, ribelo/bwl in both directions and scripts/test-distribution.sh passed on the development tree.
- Private fixtures checked per-client quotas, stale handles, stream cancellation, EPIPE, invalid layouts and peer isolation. Native 12/12 plus independent client/server and XDG SHM interoperability. Compositor passed a nested two-window + Wpet smoke test and the focused suite. Physical DRM/KMS output remains out of scope for the tested backends.
- wlrender tests check exact pixels. wlxkb tested separately against XKB 1.13.1 (ABNT2, US, compose). wlwindow compiled with hello in 18 lines. Live coverage for the complete extension set remains open.
- [Raw data](docs/perf/desktop/): the reusable short echo loop reached zero measured Blood allocations after warmup. 17,100 reconnects, 157,593,600 checked echoes in 150 s at 100 processes per group, 9 descriptors between groups. C, port, Bloodland and 1080p/4K series collected.
- The 0.0.23 and 0.0.25 release suites passed with scrubbing, uncached verdicts, all protocols, Cage and Weston in separate copies. Per compiler, 58 distinct unit tests in the main verifier plus four optional GPU tests. [Exact commands and coverage](docs/TESTING.md).
- Native client against wlserver, Cage and Weston, wlgen against native server (9,216 replies), native pair, independent C peers and ASan ownership checks passed. The high-level extension fixture verifies 125% and 150% scale, touch cancellation, gestures, IME edits, primary and drop reception.
- GPU device proof covers AMD ABGR8888, 320×180, stride 1280 and both sync_file directions. The [pacing study](docs/PERFORMANCE.md) covers 256 headless presentations. A separate barrier held all 100 clients live before measuring concurrent echo throughput.
- All ten demos built and presented real pixels. Wpet 4cc238b was built from unchanged source in a private workspace. [Four-surface capture](docs/showcase/desktop.gif) and [reproduction](docs/APPS.md#capture-a-private-desktop).
- Site render checked locally at 390 and 1280 pixels. The signature index is generated by scripts/api.sh. scripts/build-site.py assembles the current Markdown bundle. The compiler pin remains 0.0.23.
- 2026-12-28 · Verified API index regeneration, 6 local pages, 21 guides and the 0.0.23 development suite. Extended the private extension fixture with invalid UTF-8, successful primary retry and source drag cancellation. The extended fixture passed a scrubbed uncached release run on 0.0.23. These extra assertions have no external desktop or 0.0.25 result.
- 2026-12-28 · Both full compiler runs with Cage and Weston passed the follow-up gates, including broker, gesture and Panel workspace tests. A subsequent focused native run passed 14 tests on each compiler. See [verification](docs/TESTING.md) for exact counts. Both benchmark matrices and the 177-line nested demo were exercised locally. The updated capture uses the rebuilt Wpet. No tags or publication.
- 2026-12-28 · Scanner cleanup moved the Cube DMA-BUF demo to the opt-in tests/egl_snapshot fixture and isolated benchmark-only adapters as test code. The shipped Cube example no longer requests std.Unsafe, and SECURITY.md documents the native boundary. tests/egl.sh --release --headless --dmabuf (four tests) and tests/gpu.sh --release (two tests) passed on Blood 0.0.23.
