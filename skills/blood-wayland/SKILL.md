---
name: blood-wayland
description: Build or debug native Wayland clients, servers and custom XML bindings in Anomaly's Blood language with blood-wayland. Use for wlwindow, wlinput, wlrender, wlcompositor, wlgen, wlserver, wlnative, wl-scan, bwl and Wayland CI.
license: MIT
---

# Wayland development in Blood

Use the project's existing SDK revision when available. The examples below target the 0.1.4 Desktop Ready development checkout. Do not invent a release tag. Run commands from the SDK root. The supported target is little-endian Linux x86-64.

## Verify the environment

Check `blood --version`, `clang --version` and `pkg-config --modversion wayland-client wayland-server wayland-protocols`. The example needs Bash, Git, Clang 16+ and Wayland development files. The scanner pins Blood 0.0.23. With 0.0.25 on PATH, set `export BLOOD_TOOLCHAIN=local` for this shell.

```sh
./bwl doctor
./examples/window.sh --blood
```

Expect `frame 640x360 XRGB8888` and `buffers released, window closed`. The private server checks pixels. Use this mode in CI. The plain window command connects to the active desktop and `--headless` uses an external compositor.

## Optional packages

- Use `./bwl init my-app --template app` then `./bwl -C my-app build` for the 18-line example. For a client workspace use `scripts/sdk.sh --client-only NEW_DIR hello`. Provide wlgen.Native, defer App.close and present only when dirty and ready. Use the physical size after polling the entire batch.
- Use `scripts/sdk.sh NEW_DIR desktop panel` for a nested compositor. The wlcompositor package depends only on wlserver. Keep policy in the shell. Use a private XDG_RUNTIME_DIR, unset inherited WAYLAND_SOCKET and bound client resources.
- Consult [tested scope](https://github.com/Levi1Queda/blood-wayland/blob/main/docs/PROTOCOLS.md) before claiming support. EGL, XKB, native wire and GPU tests are opt-in. One DMA-BUF transfer is insufficient evidence of zero-copy.
- Use `./bwl trace --json` for redacted probe metadata only. Avoid sharing inspect output or enabling WAYLAND_DEBUG around sensitive inputs. Use `tests/window-sdk.sh`, `tests/native.sh` and `tests/compositor.sh` for isolated regression checks.

## Choose the right output

- For an editable app with pinned Git dependencies, use the starter below. Change `tests/echo.xml` to the protocol files the app uses. Core Wayland is automatic.
- For a client workspace, run `./assemble.sh ./wlgen tests/echo.xml`. For a server, use `./assemble.sh --server ./wlserver tests/echo.xml`. The assembly directories contain source, while the starter also supplies Git commits and callback grants.

```sh
./scripts/export-local-git.sh --example ./my-wayland tests/echo.xml
./my-wayland/app/run.sh
```

Use fresh output paths. Expect `Created and destroyed a Wayland surface`. Edit `app/main.blood`. Keep both revisions from the same export and update the local Git URLs if moving the packages. For the [full manifest](https://github.com/Levi1Queda/blood-wayland/blob/main/docs/DISTRIBUTION.md), match FFI and callback grants to each dependency.

## Trace the first failure

- **Missing global** — confirm the client uses the intended display and ran a registry roundtrip. Generating an interface only supplies code. The server must advertise a compatible version. Use a private server for the [echo protocol](https://github.com/Levi1Queda/blood-wayland/blob/main/docs/COOKBOOK.md).
- **Blank window** — follow the [client](https://github.com/Levi1Queda/blood-wayland/blob/main/examples/window/main.blood) through the initial empty commit, configure, acknowledgment and first buffer commit. Wait for buffer release before reusing its storage. A frame callback alone is insufficient.
- **Server protocol error** — see the [server example](https://github.com/Levi1Queda/blood-wayland/blob/main/examples/headless-server/main.blood). Route requests by interface and opcode, track SHM events in order and check resource liveness before replying.
- **Loop stalls** — keep one reader per connection. Pair each successful prepare with a read or cancellation before unrelated work. See the [poll integration](https://github.com/Levi1Queda/blood-wayland/blob/main/docs/LOOP.md).

For SDK changes run `tests/verify.sh` with a C compiler and `wayland-scanner` available. For app changes verify the app's actual protocol exchange in addition to the SDK example.

## Release checks

Run `tests/compositor.sh --release` for gesture routing, workspace commit
and foreign observer isolation. Use `SDK_SECURITY_CONTEXT=1 scripts/sdk.sh
--server-only NEW_DIR` only for an explicit issuer policy. Run
`tests/extensions.sh` with private sockets. Keep the original and current
interop pins separate. `tests/interop.sh --current --bench --fetch` requires
network access. `BENCH_NATIVE=1 tests/compare.sh --bloodland CHECKOUT`
includes the opt-in native transport. Report matched pairs within a run,
including losing cases.
