---
name: blood-wayland
description: Build, test, migrate or debug Wayland clients, panels, compositors and XML bindings in Anomaly's Blood language using blood-wayland. Use for wlwindow, wlui, wlcompositor, wlgen, wlserver, wlnative and the SDK's ./bwl CLI.
license: MIT
---

# Wayland development in Blood

## Match the consumer's revision

Start at the SDK checkout used by the project. This skill travels with [blood-wayland](https://github.com/Levi1Queda/blood-wayland). If copied elsewhere, resolve the paths below from the SDK root. The local `./bwl` command belongs to this SDK. The separate `ribelo/bwl` repository has a different API.

```sh
./bwl version
./bwl doctor --json
```

Compare the reported SDK and compiler with `bwl.lock`, `workspace.blood` and the consumer's `package.lock` where present. For Git exports, compare each generated package revision with its entry in `REVISIONS.txt`. The scanner tag and generated package SHAs serve different purposes.

Use the matching checkout's `docs/API.md`, `docs/MIGRATION.md` and `docs/PROTOCOLS.md`. For generated signatures, inspect the assembled package with `blood map --sig 'wlgen/protocol_*.blood'`. A root `blood check` covers the scanner. Build the consumer to catch errors in its app and selected protocols. When upgrading, review the lockfile diff after regeneration.

## Choose the smallest working example

- **Window or panel.** Start with `examples/hello/main.blood` or `examples/panel/main.blood`. Use `wlwindow.App` for input and clipboard. Provide `wlgen.Native`, defer close, handle the whole poll batch, check `ready(id)` and draw at the latest physical `size(id)`. Keep dirty state if presentation returns false. Check `is_panel(id)` for XDG fallback.
- **Official UI.** When `ui-adapter/` is present, follow `docs/UI-ADAPTER.md`. Keep a model and a `wlui.Surface` per window. Route the poll batch before presenting. With XKB, use one keyboard per surface and route each event once through `xkb_event`. The optional adapter has limited painting and text support.
- **Protocol without a window.** See `examples/inspect/main.blood` for globals. Check advertised versions after roundtrip. Generated XML alone cannot enable a missing global.
- **Server or compositor.** Use `examples/headless-server/main.blood` for one private display and `examples/desktop/` for a shell. Keep desktop policy in the shell. Check resource liveness before delayed replies. Pair `render_output` with `present_output` for independent clocks. See `docs/COMPOSITOR.md`.
- **Transport.** Default packages use system libwayland. Choose `wlnative` for direct wire I/O and `NativeWindow` for the experimental single-window client. The C ABI fixtures in `tests/` are process-local tests. Never install them over system libraries.

## Build and verify

For a new project, choose an unused directory. Use the `app`, `window`, `panel`, `client`, `server` or `compositor` template. Edit the sources under `app/`. For existing projects with a lockfile start with the locked build.

```sh
./bwl init my-app --template app
./bwl -C my-app generate
./bwl -C my-app build --locked
./bwl -C my-app test --locked
```

To generate a client and server and consume both as Git dependencies, substitute the project's XML for the fixture. Core Wayland is automatic. Preserve the FFI and callback grants in the generated manifests.

```sh
./scripts/export-local-git.sh --example ./my-wayland tests/echo.xml
./my-wayland/app/run.sh
```

Expect `Created and destroyed a Wayland surface`. For source-only assembly, use `./assemble.sh ./wlgen tests/echo.xml` or `./assemble.sh --server ./wlserver tests/echo.xml` with fresh paths.

Pick the check matching the change. Verify the consumer's actual behavior as well.

- `./examples/window.sh --blood` checks a private 640 × 360 frame, release and close. Plain `window.sh` uses the live session.
- `./examples/headless-scale.sh` checks five submitted and composited frames without a desktop.
- `./examples/desktop-bridge.sh --headless --verify` checks two UI windows. It fetches pinned upstream sources unless `BLOOD_UI_SOURCE` names a local Git checkout. Use this workspace path if direct `.Blood` linking rejects a user-local Clang header.
- `tests/compositor.sh --release` exercises input, SHM and virtual outputs. `tests/native.sh` covers native transport. For the SDK suite use `tests/verify.sh` and the release command in `docs/RELEASE.md`.

## Diagnose failures

For a blank XDG window, check the initial empty commit, configure, acknowledgment and first buffer commit in order. A frame callback controls pacing. Wait for buffer release before reusing storage. For partial updates keep a complete image and retain accumulated damage until submission succeeds.

If polling stalls, keep one reader per connection. Match every successful prepare-read with read-events or cancellation. See `docs/LOOP.md`. Use a private runtime directory with inherited display and socket variables cleared for test pairs. Live inspection and tracing connect to a session and may reveal desktop metadata.
