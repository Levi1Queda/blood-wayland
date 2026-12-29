# Integration experiments for 0.1.6

Use Linux x86-64, Blood 0.0.26 and the [normal build tools](../README.md#quick-start).
All checks run on local files and private sockets. The UI and ABI
experiments live outside the default package set.

## Official Blood UI on a private Wayland display

Run `./examples/desktop-bridge.sh --headless --verify` to fetch the pinned UI
revision and run the two-window test. For an offline build, set
`BLOOD_UI_SOURCE` to the absolute path of a local checkout or bare repository.

Alternatively, pass a local checkout containing the [Blood 0.0.26 sources](https://github.com/anomalyco/blood/tree/5e39bf1df33b6f948a10ad29dc8060682bf0233d/pkg/ui).
The runner reads the pinned Git objects and stages them in a temporary
workspace. An existing checkout needs no edits. To start without one, use
a new directory for the upstream clone.

```sh
git clone --depth 1 --branch v0.0.26 https://github.com/anomalyco/blood.git /tmp/blood-ui-source
tests/official-ui.sh /tmp/blood-ui-source
```

The [counter client](../tests/official-ui/client.blood) uses the optional
[wlui adapter](UI-ADAPTER.md) with two independent scenes. The
[private compositor](../tests/official-ui/server.blood) drives keyboard
and pointer input, changes focus, resizes one window 100 times and checks
pixels at 125%, 150% and 100%. The test uses the upstream UI sources in
a temporary workspace. For a direct package import with Fedora system Clang, run
`tests/official-ui.sh --external`. See the [header path limitation](UI-ADAPTER.md#external-ui-import).
The standard SDK has no dependency on ui.

The [0.1.5 fixture](https://github.com/Levi1Queda/blood-wayland/blob/v0.1.5/docs/EXPERIMENTS.md)
used a single button and two frames. Use that tag to repeat the old test.

## Experimental client ABI

Run `tests/client-abi.sh` to compare registry discovery, compositor binding,
roundtrips, SHM pixels, buffer release and server shutdown with one C executable. The [compatibility
report](CLIENT-ABI.md) lists the 40 tested client exports, buffer reuse, default
queue dispatch and the missing features. Keep the prototype
isolated from desktop applications.

## Experimental libwayland-egl ABI

```sh
tests/egl-abi.sh
```

Requires wayland-egl development files including wayland-egl-backend.h,
a C compiler, nm and ldd. The runner builds the [Blood implementation](../tests/abi/egl/window_tests.blood)
as an isolated shared object. A single [C consumer](../tests/abi/egl.c)
compiled against the system headers runs twice. First it uses the system
library. Then it loads the test library only for that process. The runner
compares the four exported Wayland symbols, callback sequence, attached
size, resize offsets, invalid dimensions and nullable output parameters.

The prototype implements the version 3 window layout on Linux x86-64.
It accepts trusted ABI pointers and calls pointers supplied by the driver.
The test uses a stand-in surface and driver callbacks. Real Mesa drivers,
EGL rendering and general client, server and cursor ABI compatibility
remain separate work. Never install this test library system-wide.
The existing [interoperability runner](INTEROP.md) exercises another
project's libwayland replacement separately.

## Independent virtual outputs

```sh
tests/compositor.sh --release
```

Use [per-output presentation](COMPOSITOR.md#virtual-outputs-and-private-controls)
when devices have separate refresh schedules. The [integration test](../tests/compositor/management.blood)
checks independent paint history, a callback visible only on a secondary,
a spanning window, a sleeping output, reactivation and removal. The first
output that presents a spanning window completes its callback once.
The [virtual clock tests](VIRTUAL-OUTPUTS.md) also cover 1,000 movements,
explicit scaling and removal during interactive move and resize.
These are virtual software outputs. No DRM/KMS hardware is exercised.
