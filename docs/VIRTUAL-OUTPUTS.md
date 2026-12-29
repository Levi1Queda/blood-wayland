# Virtual output checks for 0.1.6

Run the [compositor test](../tests/compositor.sh) on Linux with the
[SDK build prerequisites](../README.md#quick-start).

```sh
tests/compositor.sh --release
```

The runner builds the client, server and compositor in a temporary
workspace. It clears `WAYLAND_DISPLAY` and `WAYLAND_SOCKET`, sets a private
`XDG_RUNTIME_DIR` and checks that the sockets disappear on exit. The
[test](../tests/compositor/virtual_outputs.blood) drives both ends of real
Wayland connections in one thread. It uses XDG toplevels and SHM buffers.

## What the clocks measure

One step represents exactly 1/120 s. The secondary has a deadline every
step, the primary every second step. At each deadline the test checks
`output_needs_frame` before rendering and calling `present_output`.
See [per-output presentation](COMPOSITOR.md#virtual-outputs-and-private-controls).

- For one simulated second, one client per head keeps requesting frames.
  The secondary presents 120 times. Each of the 60 primary callbacks stays
  pending across secondary presentations until the primary presents.
- Both clocks keep running for a second with no changes or callbacks.
  All 180 deadlines must pass without a repaint. A subsequent power cycle
  must reconstruct the unchanged secondary image in an overwritten buffer.
- A spanning surface gets one `wl_callback.done` on the first intersecting
  head to present. The test covers both orders, matches the callback proxy
  and checks for unexpected completions on the other head.

These rates describe the test scheduler. The virtual modes still advertise
60,000 mHz and the server still supplies monotonic callback timestamps.
The test ignores those timestamps. It measures neither physical refresh
nor elapsed presentation latency.

## What counts as a transition

Two 12 × 8 logical outputs keep the pixel checks inexpensive. Each of 100
XDG pointer drags moves a 6 × 4 window through ten positions, across the
boundary and over a second window. Each of the 1,000 positions gets new
SHM content and a callback. The test checks focus, title, hit testing and
both BGRA images against the expected window order and background.

Each drag also includes sleep, wake and unplug with callbacks in flight.
The sleeping secondary requests no frames. The primary completes its own
callback, then the secondary repaints on wake. Removal brings the stranded
window to the primary and ends its move. Repeating the last pointer position
and releasing the button must leave the window and its callback on the
primary. Removing an unrelated head must preserve an ongoing move.
A separate check removes the secondary during a bottom-right resize.
The client receives a configure with the resizing state followed by one
without it. Further motion must leave the migrated window on the primary.
These extra operations do not count toward the 1,000 positions.

The primary keeps a second, incremental image from `render`. Every primary
presentation compares it byte for byte with `render_output`. The report
sums the areas of returned damage rectangles and compares them with the
total area of full primary frames. The secondary always renders full frames.
These are logical pixel counts, including the cadence checks, without
counting the comparison image twice.

## Scale and membership

A separate pass moves a 320 × 180 logical window across two 320 × 180
outputs. The client receives the desktop-wide fractional scale preference
and keeps the viewport destination fixed. At 100%, 125%, 150% and 200% the
committed buffers must be 320 × 180, 400 × 225, 480 × 270 and 640 × 360.
The final move returns to 100%. The test checks `wl_surface.enter` and
`leave`, logical geometry, callbacks and pixels at each position.

Scale changes are explicit. This pass does not select a scale automatically
per monitor. The drag test keeps the window on a sleeping output until wake
and exercises migration on removal. The example shell's policy for moving
windows on power-off and keeping title bars accessible is outside this test.
