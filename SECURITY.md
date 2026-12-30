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
  `render/egl/package.blood`, `render/syncobj/package.blood`, `input/xkb/package.blood`,
  `native/package.blood`, `extensions/package.blood` and the corresponding test
  manifests: each declares only the symbols or libraries that package links.
  The packages ship Blood source and link system libraries; they do not load
  arbitrary native code.
- `FFI_DEP` in examples, compositor and test manifests: native calls are granted
  only to reviewed local SDK packages (`wlgen`, `wlserver`, `wlegl`, `wldmabuf`, `wlsync`,
  `wlrender`, `wlwindow`, `wlxkb`, `wlext`, `wlnative` and `wlcompositor`).
- The optional `wlsync` package issues Linux x86-64 DRM ioctls. Use
  dedicated render-node descriptors and trusted DMA-BUF producers.
  The test fixture alone opens /dev/udmabuf. Validation of pitch and
  offsets cannot prove that a foreign allocation is safe to import.
- `LIBC_BYPASS` in `tests/interop/client.blood`,
  `tests/interop/compositor.blood` and `tests/bwl-peer/echo.blood`: the `bwl`
  interoperability peer uses `ScmSys` and socket helpers that sit on
  `std.os.Libc`.

The unsafe exception is isolated to tests and opt-in extensions:

- The [client ABI fixture](tests/abi/client/roundtrip_tests.blood) calls
  listener pointers supplied by the trusted C consumer. Keep the listener,
  proxy and user data alive. The consumer
  can retire a completed callback or bind a global during delivery.
  Never disconnect or dispatch recursively from a listener.
  The [private runner](tests/client-abi.sh) links this fixture only inside
  its temporary workspace. The [supported call patterns](docs/CLIENT-ABI.md)
  cover a narrow Linux x86-64 test case. Never use the prototype in place
  of a system library.

- The two `UNSAFE_CODE` findings in the original EGL prototype cover
  resize and destroy. [The entire fixture](tests/abi/egl/window_tests.blood)
  lives outside the SDK. Both `std.Unsafe` sites and the `@indirect` grant
  remain explicit. [The runner](tests/egl-abi.sh) runs its Blood tests,
  then builds the same source in a temporary workspace for the independent
  C consumer. Blood excludes test batches from static libraries by default.
  Never install this library or load it into a desktop session.
- Only a trusted in-process driver may write the Linux x86-64 v3 window.
  The caller serializes access, supplies valid output pointers and owns
  a live window from create through exactly one destroy. The driver owns
  its private data, attached dimensions and optional hooks. Keep the
  driver loaded and its data live through the last callback. Null and
  version checks cannot authenticate addresses or detect stale pointers.
  Resize writes pending geometry before calling the current hook and
  never accesses the window afterwards. Destroy calls its hook before
  freeing the window. The hook must return normally, without freeing or
  recursively destroying the window. No access is valid after destruction.
- `tests/official-ui.sh` builds the upstream UI package, including native
  code, in a temporary workspace from the pinned Blood revision.
- `tests/libwayland-blood/main_tests.blood` is a benchmark-only adapter for the
  external `libwayland-blood` port. Its API exposes `wayland.Native` as
  `std.Unsafe`, `wayland.C` and `wayland.Call`, so the adapter must provide
  `std.Unsafe`. It is not built into the SDK; the file holds the test that checks
  its batch argument.
- The [GPU runner](tests/gpu/main_tests.blood) provides `std.Unsafe`
  once to wire `wlegl.Extensions` for the optional fence, GLES window and
  NV12 tests. Blood requires this permission for indirect EGL calls.
  The window and NV12 modules receive typed services and cannot select
  arbitrary function addresses. Only the NV12 branch provides the device
  fixture and DRM services. The runner is built in an isolated workspace
  by `tests/gpu-workspace.sh`. Its binary still trusts the native driver.
  `tests/egl_snapshot/main_tests.blood` separately checks snapshot import
  and export.
- `render/egl/dmabuf.blood` exposes the `wlegl.Extensions` service for callers
  that opt in to `eglGetProcAddress` and `@indirect`. Blood 0.0.23 requires the
  application to declare `ffi: Ffi {}` and provide `std.Unsafe` around that
  service. The default `wlegl.Native` renderer, `examples/cube` and the client,
  server and scanner paths do not use this privilege.

The scanner does not build or run the project. Treat its score as a static
check, not a security audit.
