# Three integration experiments in 0.1.5

Use Linux x86-64, Blood 0.0.26 and the [normal build tools](../README.md#quick-start).
All three checks run on local files and private sockets. The UI and ABI
experiments live outside the default package set.

## Official Blood UI on a private Wayland display

Pass a local checkout containing the [Blood 0.0.26 sources](https://github.com/anomalyco/blood/tree/5e39bf1df33b6f948a10ad29dc8060682bf0233d/pkg/ui).
The runner reads the pinned Git objects and stages them in a temporary
workspace. An existing checkout needs no edits. To start without one, use
a new directory for the upstream clone.

```sh
git clone --depth 1 --branch v0.0.26 https://github.com/anomalyco/blood.git /tmp/blood-ui-source
tests/official-ui.sh /tmp/blood-ui-source
```

The [client](../tests/official-ui/client.blood) declares a real
`ui.View.button_box` and feeds Wayland pointer events to `ui.Scene`.
The official engine handles layout and hit testing. A test implementation
of `ui.engine.Backend` draws the projected button and label with wlrender
and submits the image through wlwindow. The [server](../tests/official-ui/server.blood)
uses wlcompositor to send a primary-button click at (80,16) and check
pixels in two frames. The logical button grows from 96 to 160 points on
a 240 × 120 surface. At 125% the SHM images are 300 × 150 pixels.

This is a fixed-size software example with deterministic OutlineText
metrics. It does not implement arbitrary styles, text shaping, accessibility,
fullscreen or GPU rendering. The official UI package includes native code.
On the test machine an external `.Blood` build rejected a Clang resource
header outside the package directory. The test uses unmodified upstream
packages as workspace members. The SDK itself gains no dependency on ui.
The manual CI workflow runs this check on the 0.0.26 job.

## Experimental libwayland-egl ABI

```sh
tests/egl-abi.sh
```

Requires wayland-egl development files including wayland-egl-backend.h,
a C compiler, nm and ldd. The runner builds the [Blood implementation](../abi/egl/window.blood)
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
These are virtual software outputs. No DRM/KMS hardware is exercised.
