# Why wouldn't the calculator open?

GNOME Calculator opened on one virtual screen and disappeared on another.
Both were running Weston. Changing the height from 360 to 720 pixels made
the difference. We ran the same Fedora executable both times.

Blood Wayland is a Wayland SDK. Its experimental `bwl diagnose` command
shows where an existing application got stuck while opening its first
window. You can try it without porting your app, rebuilding it or installing
Blood.

## Try it with a terminal

From this checkout on Linux, with Python 3.9+, Cage and foot available, run

```sh
./bwl diagnose --headless -- /usr/bin/foot -c /dev/null -S -H /usr/bin/true
```

**Use a disposable instance.** This launches a new process and stops it
after the first frame, an error or a five-second deadline. Use trusted
programs. The private display is not a sandbox.

On Fedora 45 we saw `configure`, `ack_configure`, a buffer commit and
`frame.done` on callback 56. The number can change. The terminal had
several decoration surfaces. The probe followed the main window's own
callback. Without `--headless` the probe uses the selected Wayland display.

## Reproduce the failure

Use GNOME Calculator and Weston with its headless backend, Pixman and
kiosk shell. The following commands select GTK's software renderer and
in-memory settings. Run them from the SDK root. The first exits 1 by design.

```sh
export GDK_BACKEND=wayland GSK_RENDERER=cairo GTK_A11Y=none GSETTINGS_BACKEND=memory
tests/weston.sh --run ./bwl diagnose -- gnome-calculator
BWL_WESTON_HEIGHT=720 tests/weston.sh --run ./bwl diagnose -- gnome-calculator
```

Here are the key lines from the 640 × 360 run.

```text
configure serial=1 width=640 height=360 fullscreen=True
ack_configure serial=1
set_min_size width=360 height=616
set_window_geometry width=640 height=616
attach buffer=17
frame.request callback=20
commit.buffer buffer=17
protocol_error geometry_exceeds_fullscreen
xdg_wm_base#12 code=4 invalid_surface_state
```

The application acknowledged Weston's request. Its minimum height was
616 and it submitted a window 256 units taller than the fullscreen limit.
Weston rejected that state. Code 4 alone covers several invalid states.
The geometry and the fullscreen flag narrow it down.

At 640 × 720 the same executable requested 640 × 720 and got
`frame.done callback=20`. If you maintain the test environment, try a
taller output. If small screens are a requirement, check how the toolkit
handles a minimum size that exceeds the fullscreen limit. A seven-line
GTK window reproduced the failure even with the probe removed.

## Use it in a build

Copy [diagnose.py](../tools/diagnose.py) into a separate project. It uses
only the Python standard library. With headless Cage and your program
available, run

```sh
python3 -I diagnose.py --headless --json -- ./my-app > first-window.json
```

Keep the JSON when the command exits nonzero. Start with `last_stage`,
then read `status` and the ordered `trace`. A `finding` is the probe's
interpretation. A `protocol_error` comes from the server.
A missing ACK produced `missing_ack_configure` and
Weston's `xdg_surface` error 3 in the [independent C test](../tests/diagnose-client.c).
A timeout, crash or disconnect gives no such proof. Run
`tests/diagnose.sh` for the regression with Weston, a C compiler,
pkg-config, wayland-scanner, wayland-client headers and wayland-protocols.

## What the probe can see

- One Linux client that honors `WAYLAND_SOCKET`, one connection and the
  first XDG toplevel with a shared-memory buffer. Use a foreground
  process. Launchers that delegate to an existing session, multiple
  connections and GPU buffers are outside this pilot.
- The probe relays bytes and file descriptors. It reports selected protocol
  fields and discards app output. It never reads SHM contents. The compositor
  sees the relay's process credentials. Timing can change.
- Success requires a matching configure acknowledgment and the server's
  frame callback for the first buffer commit. A client can legally omit
  the callback. In that case the check cannot confirm it. The probe does
  not verify pixels, actual display on a monitor or a clean shutdown.
  The [private SDK test](FIRST-WINDOW.md) checks two rendered pixels.
- Tested locally with GNOME Calculator 51.1, GTK 4.24.2, foot 1.28.0,
  Cage 0.3.1, Weston 15.0.2 and libwayland 1.26.0. Minimum sizes vary
  with fonts, settings and software versions.
