# Blood Desktop and wlcompositor

[Blood Desktop](../examples/desktop/) is a single-output software compositor. Run it in a Wayland window or on a private headless socket. The optional [wlcompositor](../compositor/) package depends only on an assembled [wlserver](SERVER.md). The nested example uses wlwindow for its connection to the outer compositor.

## Run the desktop

From the SDK checkout, use Blood 0.0.23 and an unused output directory.

```sh
scripts/sdk.sh /tmp/blood-demo desktop monitor panel window
cd /tmp/blood-demo
blood build desktop.main --dev -o ./blood-desktop
blood build monitor.main --dev -o ./input-monitor
blood build panel.main --dev -o ./blood-panel
blood build window.main --dev -o ./sunset
./blood-desktop --nested --socket blood-demo
```

In another terminal, send only these clients to the new socket. Leave the outer session's environment unchanged.

```sh
cd /tmp/blood-demo
WAYLAND_DISPLAY=blood-demo ./blood-panel &
WAYLAND_DISPLAY=blood-demo ./sunset &
WAYLAND_DISPLAY=blood-demo ./input-monitor
```

Click to raise and focus. Hold left Super and drag a toplevel with the primary button to move it. F1 through F4 select workspaces. The outer compositor may reserve these shortcuts. The monitor shows its own pointer position, button state, focus and counts of clicks, scroll events and key presses. It keeps no key codes or text. Use `--once` to exit on its first frame callback or `--capture` to print the frame line and wait for stdin.

Headless is the default. This Bash example captures one real frame and exits after the client disconnects.

```bash
(
    unset WAYLAND_DISPLAY WAYLAND_SOCKET
    export XDG_RUNTIME_DIR=$(mktemp -d)
    trap 'rmdir "$XDG_RUNTIME_DIR"' EXIT
    coproc DESKTOP { exec ./blood-desktop --headless --until-idle --capture frame.bgra; }
    pid=$DESKTOP_PID
    exec 4<&"${DESKTOP[0]}"
    read -r socket <&4
    WAYLAND_DISPLAY="$socket" ./input-monitor --once
    cat <&4
    wait "$pid"
)
```

The first line on stdout is the socket name. Without `--socket`, libwayland chooses a free name. The default output is 1280 × 720. Set `--width` and `--height` to override it. Nested mode follows the outer window's actual size. Capture writes one packed, top-to-bottom BGRA frame to the named file, replacing its contents. The capture line reports the dimensions. Use `--after 3` to wait for at least three mapped scene nodes. A subsurface counts as a node. `--frames N` stops after N presentations with a nonempty scene. Use `--until-idle` for clients that need to finish their protocol shutdown.

## Embed the framework

For a server-only build, generate the workspace from [server.list](../protocols/server.list) and the bundled wlr XML files. The generated bindings are required even when policy disables their globals.

```sh
scripts/sdk.sh --server-only /tmp/my-sdk
```

The application needs `wlcompositor` and `wlserver` with the server FFI grant. Keep ownership of the server and the output pixels. Inside `provide { wlserver.Native }`, a minimal dispatch loop is

```blood
let host = wlserver.Server.open()?
defer host.close()
let desk = wlcompositor.Desktop.open(mut host,wlcompositor.Output {},wlcompositor.Policy {})?
host.listen_named("blood-demo")?
let pixels: Vec<u8> = []
while !host.is_failed() {
    desk.dispatch(mut host,16)?
    if desk.needs_frame() {
        let _ = desk.render(mut pixels)
        // The headless backend accepts this in-memory frame immediately.
        desk.present(mut host)?
    }
}
```

- `dispatch` processes an ordered server batch, reconciles output membership and focus, then flushes replies. For a custom event loop, pass every event to `desk.handle(mut host,event)?` in order, including releases and disconnects. Handle your own event sources and call `desk.refresh(mut host)?` at the end of the batch. Desktop already calls `host.track_shm`. Check `host.has_pending()` before sleeping on the borrowed `host.poll_fd()`.
- `render` resizes the caller's vector when necessary and returns one bounding rectangle of damage in logical pixels. Reuse that same vector. Call `invalidate()` after replacing a same-size vector or when a backend rejects the frame. `present` completes committed frame callbacks after the backend accepts the image. Keep render and presentation together before processing further commits.
- `Output` contains logical width and height, integer scale (1–8), and a Wayland transform (0–7). The advertised physical mode swaps dimensions for quarter turns and multiplies by scale. The BGRA vector stays in upright logical coordinates. Use `resize` to change the output. Physical scanout and fractional output scaling are outside this backend.
- `scene()` returns mapped nodes from bottom to top. Each contains a generation-checked surface resource, role, bounds and stacking root. Resources include the client identity. Preserve the full handle, since two clients can use the same numeric ID. `hit(x,y)` traverses the same scene in reverse and evaluates committed input regions. `title` and `app_id` expose client-supplied metadata.
- [Policy](../compositor/policy.blood) sets the default floating size, background RGB, focus on map, click-to-raise and clipboard availability. Shells can call `place`, `raise`, `focus`, `resize_window`, `close_window`, `send_to` and `switch_to`. Call `refresh` after layout changes before delivering input. Layer surfaces span workspaces. `work_area()` accounts for positive edge reservations.
- Feed `motion` logical integer coordinates, `button` Linux button numbers, `key` evdev key codes and `axis` a Wayland axis plus a signed 24.8 value. A press holds the pointer target until release. The keyboard advertises an XKB v1 US map via a NUL-terminated memfd. Clients resolve its standard XKB includes locally. Basic Shift, Control, Alt, Super, Caps Lock and Num Lock masks are supplied. Key repeat is disabled.

## Protocol scope

The framework publishes wl_compositor v4, wl_subcompositor v1, wl_shm v1, xdg_wm_base v1, zwlr_layer_shell_v1 v4, wl_output v3, wl_seat v5 and optionally wl_data_device_manager v1. These are the negotiated versions of an experimental desktop subset.

Surface commits copy XRGB8888 or premultiplied ARGB8888 from the checked SHM layout before buffer release. Stride padding is skipped. Synchronized children retain private cached pixels and callbacks until the ancestor applies the state. Position and sibling order follow the parent commit. An effectively desynchronized child can commit independently. Rendering uses integer downsampling, all eight buffer transforms, clipped source-over blending and an opaque background. Surface damage is bounded to the output. Buffer damage conservatively repaints the surface.

XDG covers the initial empty commit, configure and acknowledgement, title and app ID, geometry, size hints, maximize and fullscreen requests, and popup placement using a snapshot of the positioner. Popup constraints use flip, slide and resize in that order. Layers support anchors, margins, exclusive zones, input regions and keyboard interactivity. The nested demo relies on the outer cursor. Custom cursors, touch, popup grabs, GPU buffers, DRM/KMS and physical monitor hotplug remain outside the tested implementation.

### Desktop extensions

The private demo enables workspace control, foreign toplevel listing and gestures. All three switches default to false in embedded compositors. Workspace control and foreign listing grant access to **every client on this socket** when enabled.

- `ext_workspace_manager_v1` exposes one output group and four persistent workspaces numbered 1–4 (internal indices 0–3). Each manager stages activation independently until its commit. The last activation wins. The compositor sends state changes followed by done on refresh. Only activation is advertised. Creation, removal, assignment and explicit deactivation are ignored. Shells can still select other indices through `switch_to`, leaving all four advertised workspaces inactive.
- `ext_foreign_toplevel_list_v1` exposes mapped XDG windows across all workspaces, including their titles and app IDs. Each binding gets independent handles with a shared identifier per mapping. Updates end in done. Unmapping closes handles and remapping allocates a fresh identifier. Stopping the list ends new announcements. Existing handles keep receiving changes until closed or destroyed.
- `xdg_toplevel_tag_manager_v1` supplies `Desktop.tag(surface)` and `description(surface)`. Treat both strings as untrusted hints. Destroying the manager preserves the metadata.
- `xdg_wm_dialog_v1` supplies `dialog_parent(surface)` and `modal(surface)` for parented dialogs. The floating policy leaves input filtering to the application. Destroying the dialog clears its hints. A second live dialog for the same toplevel is a protocol error.

Tags and dialogs default on. Set `tags: false` or `dialogs: false` to omit the respective global. Workspace groups, workspace handles, dialogs and foreign handles count against the receiving client's live resource limit. A client that exhausts its quota while observing another client is disconnected.

### Clipboard selection

The default policy enables core selection. Use `Policy { clipboard: false }` to omit the global. The nested desktop keeps its clipboard separate from the host session.

For core data devices, only the keyboard-focused client can set or clear selection. Use the same wl_seat binding for the data device and the input object. An accepted serial comes from a keyboard enter, a key event or a focused pointer button event. The compositor keeps the last 32 serials for the current focus and consumes them on a successful change. Focus changes invalidate old serials and offers. The new focused client receives a fresh offer before keyboard enter. Replacing or clearing the source sends cancellation. Destroying the source clears the selection.

The compositor forwards a receive descriptor only for a current offer and advertised MIME type, then closes its copy. It never reads or stores the transferred payload. Receivers and sources are responsible for byte limits, timeouts and checking the descriptor before writing. Each source may offer up to 16 printable ASCII MIME names of 1–255 bytes. A client may bind up to eight data devices. Primary selection is available to privileged data-control devices only. Server-side drag-and-drop remains unsupported.

## Limits and verification

`Desktop.open` accepts an optional fourth `Limits` argument. Defaults are 32 clients, 64 surfaces and 512 live resources per client, 64 MiB of copied images per client and 256 MiB across clients. The image budget includes the incoming copy alongside current and cached images. The output vector is separate. Dimensions are limited to 8192 per side, regions to 256 operations and outstanding configures to 64 per surface. Invalid roles, malformed commits, short SHM reads and quota failures disconnect the offending client. `rejections()` counts local disconnects. These limits do not sandbox clients or bound every allocation in libwayland. Use private sockets with trusted test clients.

From the SDK root run `tests/compositor.sh --dev` or `tests/compositor.sh --release`. The private tests cover exact pixels, stacking and clipping, synchronized grandchildren, popup placement, layer input regions, transformed output geometry, pointer grabs, keyboard focus, clipboard transfer over a pipe, stale offers, workspace changes, malformed peers and descriptor ownership under a 64-fd limit.

The nested test boots two desktop processes on independent private sockets. It holds two Blood XDG clients open and optionally adds a real [Wpet](https://github.com/Levi1Queda/Wpet) layer-shell frame. Pass the path to an existing Wpet binary as the third argument or omit it to run the two-window case.

```sh
timeout -k 2 35 tests/compositor-desktop.sh \
    /tmp/blood-demo/blood-desktop /tmp/blood-demo/sunset ../Wpet/wpet
```

This tests nested presentation over the headless backend. Physical devices, live session input and other compositors require separate testing.

### Pointer gestures

`Policy.gestures` defaults to false. Enable it when the backend can
forward pointer-gestures-v1 events. The nested demo forwards swipe, pinch
and hold. Supply `gesture_begin` with an active pointer focus and finger
count. Call `gesture_update` with signed 24.8 deltas for swipe and pinch,
including absolute scale and incremental rotation for pinch. End the
sequence with `gesture_end`. A new sequence or focus loss cancels the
previous one. Objects created after begin receive the next sequence.
The private test verifies deltas, pinch scale and cancellation on a
replacement gesture and a pointer leave. Physical input remains unqualified.

The optional [security broker](EXTENSIONS.md) handles sockets for trusted
issuers. It provides identity metadata. It does not restrict public desktop
globals automatically. Keep workspace control and foreign-window enumeration
off on a shared socket unless every connected client is authorized.

## Viewport and fractional scale

Set `Policy { scale_120: 150 }` for 125% in an embedded desktop. A nonzero
initial value in 120–960 enables wp_viewporter and fractional-scale-v1.
Zero keeps the two globals unpublished. `prefer_scale(mut host,180)?`
changes the preferred scale for all subscribers to 150%. Call refresh
or flush the server. Clients choose whether to follow the preference.
This policy is desktop-wide. Physical monitor scale remains independent.

Viewport changes apply on commit after buffer rotation and integer
scaling. The source uses signed 24.8 coordinates. A fractional source
size needs an explicit destination. A destination uses logical pixels.
The software renderer samples the center of each destination pixel.
Destroying a viewport resets both rectangles on the next commit.
`buffer_size` and `surface_bytes` inspect the private committed copy
before transformation. The byte view borrows from the desktop until
its next mutation. `frame_pending` distinguishes an applied callback
request from a layout repaint. See the [five-frame example](INTEROP.md#native-client-scaling).

## Virtual outputs and private controls

The embedded desktop starts with logical output 0 at (0,0). Use
`add_output(mut host,mode,x,y)` for up to 15 additional virtual heads.
The result is a stable number. Inspect `heads()`, turn an output off
or on with `power(mut host,number,on)`, and unplug a secondary using
`remove_output(mut host,number)`. Call `refresh` after layout changes.
Output membership follows intersection with each visible surface.
Removal withdraws the global and brings stranded windows to the primary.
The lifetime limit is 4,095 additions per desktop.

`needs_frame`, `render` and `present` serve the original single-clock
loop. For independent refresh clocks use the three per-output methods
together, with one logical BGRA vector per head.

```blood
if desk.output_needs_frame(number)? {
    desk.render_output(number,mut pixels)?
    // This headless backend accepts the pixels immediately.
    desk.present_output(mut host,number)?
}
```

Render and acknowledge the same scene before processing more events or
changing layout. On rejection skip the acknowledgement and try again.
These methods compare visible surface identities, order, positions and
commit revisions with the last accepted frame for each head. They draw
a full snapshot when needed. Power-off suppresses demand and returns an
empty vector. Power-on forces a repaint. A callback belongs to its
surface and completes once on the first intersecting head to present it.
A removed head returns `.Closed`. Layers, maximize and fullscreen use
the primary work area. The example desktop presents one software output.

The compositor handles XDG move and resize requests during the issuing
client's pointer grab. The serial must match the held press.
After accepting the operation, the compositor sends pointer leave,
consumes motion and buttons and recalculates focus on final release.
Raising a toplevel brings its linked descendants above it in their
existing relative order. This applies to imported XDG parents too. Resize
configures honor the selected edges and size hints. An XDG minimize
request removes the window from the scene. The shell can call
`minimize(surface,false)` to restore it and `maximize(mut host,surface,on)`
to change its maximized state.

For privileged protocols, authenticate a connected client in the shell
first. Each call to `desk.grant(mut host,client,access)?` publishes a
separate global for that live client only. Keep the returned global to
withdraw it later. Existing bindings survive global removal. Disconnect
the client to revoke existing rights. The example enables none of these
grants.

- `.Windows` provides zwlr_foreign_toplevel_manager_v1 v2. It lists
  mapped toplevels, updates title, app ID and state, and accepts requests
  to activate, minimize, maximize, fullscreen or close them. Taskbar
  rectangles are hints. Both the task handle and wl_surface report output membership.
- `.Outputs` provides zwlr_output_manager_v1 v1. A configuration includes
  every head once. Test validates without applying. Apply commits the
  layout together. Stale serials receive cancelled. Each output has one
  fixed mode. The primary stays enabled at the origin. Secondary heads
  can be repositioned and disabled. Custom modes and changes to scale or
  transform fail the configuration.
- `.Power` provides zwlr_output_power_manager_v1 v1 for the virtual backend.
  Power affects output pixels and hit testing. It does not switch a
  physical panel.
- `.Export` and `.Import` provide xdg-foreign-v2. Share the opaque handle
  outside Wayland. A mapped toplevel can become the parent of another
  client's toplevel. Destruction, unmapping or revocation clears the link.
- `.Clipboard` provides ext-data-control-v1. It can read and replace the
  clipboard without keyboard focus. Primary selection is independent.
  Grant this capability only to a trusted clipboard manager. Both
  transfers use checked MIME offers and descriptor forwarding.

The [two-client integration test](../tests/compositor/management.blood)
exercises these grants, removal, stale configurations and focus changes
under a 64-descriptor process limit. To test ext-data-control with
independent programs, run `WL_CLIPBOARD_TEST=1 tests/compositor.sh`
with wl-clipboard 2.3.0. The [fixture](../tests/control.sh) creates
private displays for the clipboard and primary selection. It uses its
own runtime directory and never connects to the active desktop.
