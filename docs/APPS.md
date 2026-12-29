# Applications with wlwindow

[Quick start](../README.md#quick-start) · [Examples](../examples/) · [Protocol matrix](PROTOCOLS.md)

## Build an application

Choose an unused directory. Inside the new workspace each SDK layer is a
separate package. This command needs only the client side. Re-run the
assembler in a new directory when changing the XML set.

```sh
scripts/sdk.sh --client-only /tmp/blood-app hello paint viewer
(cd /tmp/blood-app && blood test && blood build paint.main --release -o ./blood-paint)
/tmp/blood-app/blood-paint
```

Use the [hello package manifest](../examples/hello/package.blood). Grant
`wlgen` FFI and provide `wlgen.Native` around the event loop. The
[18-line application](../examples/hello/main.blood) is the source of the
README example. For an editable app outside the SDK use
`./bwl init my-app -t app`. See [DevTools](DEVTOOLS.md) for custom XML.

## Lifetime and redraw

1. Open `wlwindow.App.open()?` and immediately `defer app.close()`.
   For a private display pass a fresh owned connection to
   `App.from_connection(wlgen.Connection.open_named(name)?)?`. Failure
   consumes that connection. The default lookup respects WAYLAND_SOCKET.
2. Call `app.window(wlwindow.Options { title: "Example" })?`. The returned
   u64 ID is unique within this App. Use `surface(id)?` and the public
   `app.connection` for additional protocols. Keep one reader. Do not
   manually destroy managed roles, buffers, callbacks or the connection.
3. `poll(ms)?` processes pings, acknowledges configure, updates input and
   returns typed events. Match `.Resize { id, .. }` to mark a window dirty.
   Configure sizes are suggestions in logical coordinates. `size(id)?`
   returns the latest physical pixels after the entire batch.
   `logical_size(id)?` returns surface dimensions.
4. When dirty and `ready(id)`, draw, then use `present(id,pixels)?`.
   A false result means keep the redraw pending. `.Frame` permits another
   frame. The swapchain checks buffer releases separately. The
   `presentation: true` option requests a `.Presented` or `.Discarded`
   result when available, with one outstanding feedback object per window.
   Interpret seconds and nanoseconds using the compositor's clock ID.
5. `.Close` marks a window closing. Dismiss children in reverse order,
   then `dismiss(id)?` for independent windows. `closed(id)` is true for
   closing and retired IDs. Final close attempts ordered destruction,
   flushes and always releases the connection and remaining storage.

`Options` defaults to 640×360, two buffers, opaque XRGB8888, automatic
scale and a server decoration preference. Use `buffers: 3` for triple
buffering and `transparent: true` for premultiplied ARGB. A window is
limited to 8,192 per side and 16,777,216 physical pixels. Up to 64 windows
are allowed. Budget memory for the application, swapchain and retained
compositor snapshots. A missing compositor v4 or SHM is fatal. An ordinary
window needs xdg-shell. `panel: true` requests an exclusive top layer,
falling back to a toplevel without layer shell. Query `is_panel(id)?`.

Use `state(id,.Maximized)`, `.Fullscreen`, `.Minimized` or `.Normal`
for compositor requests. The desktop decides whether to honor them.
`resize(id,edge,serial)` starts an interactive resize. `popup(parent,anchor,size)`
positions a non-grabbing popup below a mapped parent. Use `client_side(id)`
to check negotiated decoration mode. The [Multi Window](../examples/multiwindow/)
example reserves 32 pixels for `titlebar` and routes pointer presses to
`titlebar_click`. A canvas drawn by the application has no implicit chrome.

## Input, deadlines and data

- `watch(fd,mask)` borrows an external descriptor. Call `unwatch(fd)`
  before closing it. `.Ready` carries the revents mask. Up to 15 watched
  descriptors share one poll with the display. `enable_clipboard` reserves
  eight slots, leaving seven for application use. `after(token,ms)` replaces
  a one-shot timer, `cancel(token)` removes it. At most 256 are armed.
- App follows the first available seat and its pointer, keyboard and
  touch capabilities. Bind additional independent seats with
  `wlinput.Seat.bind`. Pointer coordinates x/y are logical and px/py are
  physical. Scroll uses fractional values. Wheel preserves value120 units.
  Touch, pinch, hold, swipe and relative movement retain generated fields.
  `cursor(.Hidden)` requires a valid enter serial. Shapes use cursor-shape.
  `capture(id,.Locked)` and `.Confined` request constraints, `.Free`
  releases them. Check the boolean result. Actual activation is asynchronous.
- `.Keymap` carries bounded, terminated XKB bytes. The adapter closes the
  descriptor. Use [wlxkb.Keyboard](../input/xkb/keyboard.blood) with
  `wlxkb.Xkb` for layout, masks, dead keys and compose. Feed physical
  key codes directly, with no additional offset. Arm `app.repeat(key)`
  for repeatable keys. Reset compose on keyboard leave. Use text-input-v3
  on IME enter. `Ime.update` applies UTF-8 edits atomically at done.
  [Notes](../examples/notes/) illustrates these calls.
- `enable_clipboard()?` subscribes to offers. Use `offer(.Clipboard,serial,text)`
  on a focused action and `paste(.Clipboard)` on a paste action. Substitute
  `.Primary` for primary selection. To start a text drag use
  `drag(id,serial,text)`. A target can `accept_drop()` on enter and request
  `paste(.Drop)` on drop. Never log payloads. Supported MIME values are
  text/plain and text/plain;charset=utf-8. Pipes are nonblocking, limited
  to eight concurrent transfers, 1 MiB each and 10 seconds. Keep polling
  for `.Transfer(.Text { .. })` or `.Transfer(.Cancelled(_))`. Invalid UTF-8
  is rejected. Closing the app closes pending descriptors.
- `.Other` retains low-level events for protocols outside the wrappers.
  Descriptor ownership transfers only through `take_fd`. Unhandled files
  must be closed or they persist until the connection closes.

## Software rendering

[Canvas](../render/canvas.blood) owns contiguous premultiplied BGRA pixels.
`clear`, `fill`, `circle` and `stroke` replace pixels. `over` applies a
clipped, nearest-neighbor transformed image with source-over alpha.
`premultiply` converts straight 0xAARRGGBB values. Submit the bounding
rectangle from `damage()` with `present_damage`. Call `clean()` only after
a successful submission. Supply the entire image and include every changed
pixel since the previous successful commit in the rectangle. The first
upload for each slot is complete. Later uploads copy only the union of
the damage this slot missed. Backpressure leaves all damage with the caller.
[NativeWindow](NATIVE.md#experimental-native-window) takes full frames. `text` is a small-cap status font with
Portuguese accents. Other Unicode scalars use a replacement glyph.
`ppm()` and `from_ppm()` use binary P6 with maximum value 255.

## Ten applications

Pass the directory name to `scripts/sdk.sh DIR NAME` and build
`blood build NAME.main --release -o ./demo` inside DIR. Run the binary on
a display. The fullscreen captures below come from a private Cage session.

- [Paint](../examples/paint/) draws with the left button. Right erases, the wheel changes brush size, C clears and S creates paint.ppm. `--export NEW.ppm` saves the starter frame including chrome. [Capture](showcase/paint.png)
- [Notes](../examples/notes/) edits a UTF-8 scratch buffer by Unicode scalar. Arrow keys, home, end, backspace and delete edit at the caret. Ctrl+C copies the document, Ctrl+V inserts, Ctrl+S creates note.txt or the specified new path. Existing files are preserved. No grapheme shaping, file reopening or automatic saving. Requires xkbcommon and XKB data. [Capture](showcase/notes.png)
- [Panel](../examples/panel/) displays the layer mode and elapsed seconds. The [desktop capture](showcase/desktop.png) shows it reserving the top edge.
- [Viewer](../examples/viewer/) opens a P6 file or draws a test image. Scroll to zoom, R rotates and F fits. [Capture](showcase/viewer.png)
- [Cube](../examples/cube/) animates a GLES mesh with software fallback. See [EGL](EGL.md).
- [Desktop](../examples/desktop/) runs headless by default. Use `--nested` for an outer window. [Controls and limits](COMPOSITOR.md)
- [Multi Window](../examples/multiwindow/) runs two toplevels and tests a popup in `--once` mode. [Capture](showcase/multiwindow.png)
- [Protocol Inspector](../examples/inspector/) shows the registry. Tab switches filters. See [DevTools](DEVTOOLS.md).
- [Clipboard](../examples/clipboard/) offers text on left click and requests it on right click. [Capture](showcase/clipboard.png)
- [Input Monitor](../examples/monitor/) shows motion and counts without logging keys. [Capture](showcase/monitor.png)

## Capture a private desktop

The capture requires Cage, grim, FFmpeg, the Notes prerequisites and a Wpet
binary. To build a separate copy of Wpet against this checkout, use an
existing sibling Wpet source tree. No command changes the sibling.

```sh
SDK_EXAMPLE_DIR="$PWD/../Wpet" scripts/sdk.sh --client-only /tmp/wpet-sdk app
(cd /tmp/wpet-sdk && blood test && blood build wpet.main --release -o ./wpet)
python3 scripts/showcase.py /tmp/blood-captures /tmp/wpet-sdk/wpet
```

The [capture driver](../scripts/showcase.blood) replays Super-drag, focus
changes and a heart-shaped brush stroke through the [desktop controls](../examples/desktop/controls.blood).
The compositor renders four live clients on a private 1280 × 720 output.
FFmpeg encodes [160 frames at 20 fps](showcase/desktop.gif). The script
also captures each app separately in headless Cage. This is scripted input
and playback timing, not a refresh-rate test.

When preparing a release, update `SAMPLE_VERSION` in the Notes example.
The capture checks the version reported by Notes against `./bwl version`.
Copy `desktop.gif`, `desktop.png`, `notes.png` and `capture.json` together
from the output directory to `docs/showcase/`. Run `python3 tests/site.py`
to check the version and hashes. The recording uses Wpet at `4cc238b`.

## Follow workspace changes

The [windowless observer](../examples/windowless-observer/) reads four workspace names
and a separate client’s window title on a private compositor.

[Panel](../examples/panel/main.blood) subscribes through
`wlwindow.Workspaces.open(mut app.connection)?`. Feed Other events to
`handle` in order. A true result makes the latest atomic snapshot available
through `items()`. A missing manager yields an empty list. Displayed indices
are local to that snapshot. `activate(mut app.connection,index)?` sends
activate and commit only when the handle is still available and advertises
the capability. A successful request is not confirmation. Wait for the
next snapshot. The panel displays up to four workspaces and clicking a number
requests activation. The private `--test-switch` mode checks the state
change to workspace 3.
