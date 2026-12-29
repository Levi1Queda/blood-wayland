# Security

## Reporting a vulnerability

Report a problem privately through a
[GitHub security advisory](https://github.com/Levi1Queda/blood-wayland/security/advisories/new).
Do not open a public issue for an unfixed vulnerability. Include the affected
commit or version, the protocol or binding involved, and a minimal reproduction
if possible.

This project is a developer preview. Security fixes land on `main`; there are no
backports to older preview revisions.

## Native boundary and scanner findings

The default client and server runtime wraps the system `libwayland-client` and
`libwayland-server` libraries through Blood FFI. That is the purpose of the
`wlgen` and `wlserver` packages, so Blood permissions do not limit what those
native libraries can do. Optional packages wrap XKB, EGL/GLESv2 and the
experimental native transport in the same way. The scanner reports these
deliberately:

- `FFI_SELF` in `client/package.blood`, `server/package.blood`,
  `render/egl/package.blood`, `input/xkb/package.blood`,
  `native/package.blood`, `extensions/package.blood` and the corresponding test
  manifests: each declares only the symbols or libraries that package links.
  The packages ship Blood source and link system libraries; they do not load
  arbitrary native code.
- `FFI_DEP` in examples, compositor and test manifests: native calls are granted
  only to reviewed local SDK packages (`wlgen`, `wlserver`, `wlegl`, `wldmabuf`,
  `wlrender`, `wlwindow`, `wlxkb`, `wlext`, `wlnative` and `wlcompositor`).
- `LIBC_BYPASS` in `tests/interop/client.blood`,
  `tests/interop/compositor.blood` and `tests/bwl-peer/echo.blood`: the `bwl`
  interoperability peer uses `ScmSys` and socket helpers that sit on
  `std.os.Libc`.

The unsafe exception is isolated to tests and opt-in extensions:

- `abi/egl/window.blood` is an isolated experiment built only by the
  EGL ABI runner. Its exported C functions assume valid driver pointers
  and the version 3 window layout on Linux x86-64. The two indirect calls
  invoke the driver-provided resize and destroy hooks. Never load this
  test library into the desktop session or install it system-wide.
  `tests/official-ui.sh` builds the upstream UI package, including native
  code, in a temporary workspace from the pinned Blood revision.
- `tests/libwayland-blood/main_tests.blood` is a benchmark-only adapter for the
  external `libwayland-blood` port. Its API exposes `wayland.Native` as
  `std.Unsafe`, `wayland.C` and `wayland.Call`, so the adapter must provide
  `std.Unsafe`. It is not built into the SDK; the file holds the test that checks
  its batch argument.
- `tests/gpu/main_tests.blood` checks DMA-BUF fences and pixels through
  `wlegl.Extensions`; `tests/egl_snapshot/main_tests.blood` checks snapshot
  export and import. Both are opt-in test programs, not shipped SDK code.
- `render/egl/dmabuf.blood` exposes the `wlegl.Extensions` service for callers
  that opt in to `eglGetProcAddress` and `@indirect`. Blood 0.0.23 requires the
  application to declare `ffi: Ffi {}` and provide `std.Unsafe` around that
  service. The default `wlegl.Native` renderer, `examples/cube` and the client,
  server and scanner paths do not use this privilege.

The scanner does not build or run the project. Treat its score as a static
check, not a security audit.
