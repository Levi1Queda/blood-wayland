# Present GPU frames from a Blood window

The 0.1.8 preview lets a renderer borrow a real libwayland display and
surface. The [Blood client](../examples/vulkan/main.blood) drives a
[standalone Vulkan test peer](../tests/wsi-probe.c) on a private socket.
The SDK has no Vulkan link dependency.

## Hardware check

Run from the checkout with Blood 0.0.28 on PATH and the
[SDK prerequisites](../README.md#quick-start).

```sh
./examples/headless-gpu.sh
```

This optional Linux x86-64 check needs a readable and writable DRM render
node, a Vulkan driver with Wayland presentation, EGL 1.5, OpenGL ES 2,
the Mesa DMA-BUF export extensions, development files for those APIs,
a C compiler, Cage, grim and Python 3. Set `WLR_RENDER_DRM_DEVICE` if the
compositor needs a node other than `/dev/dri/renderD128`. The clients
use the system drivers. Run on a single GPU or ensure the drivers can
share buffers. The script isolates the display and only captures the
private Cage output.

- **Vulkan** uses the same WSI test peer as the software check. It requires
  an integrated or discrete GPU with a graphics queue that supports
  presentation on the actual surface. The test client sets a fixed
  `wp_viewport` destination and drives three backing sizes at 125%, 150%
  and 100%. The peer recreates its swapchain twice on one VkSurfaceKHR.
  The software check below covers compositor-issued scale changes.
- **OpenGL ES** uses [a Blood client](../examples/gpu_window/main.blood)
  with a two-band fragment shader. It exports each frame as a single-plane
  RGB DMA-BUF and negotiates the format and modifier with the compositor.
  The client sends its file descriptor over Wayland. It never reads the
  image back to the CPU. The current exporter makes a GPU texture copy and
  waits for completion before submission.

After each frame callback, an [independent check](../tests/gpu_capture.py)
captures the composed output with grim, compares every RGB byte and
acknowledges the frame. It matches attached buffer IDs to DMA-BUF imports
in the client protocol trace and rejects SHM pools. The two-band check
also detects vertical inversion. Expect `vulkan verified` and `gles verified`.
These are correctness checks. The blocking validation and synchronous
exports are unsuitable for measuring throughput.

### Present a buffer from Blood

The example exports `gpu_window.draw_window(capture)`. The caller supplies
the EGL extension service. Use `scripts/sdk.sh --client-only ./gpu-sdk gpu_window`
for a client workspace. This adds `wlegl` and `wldmabuf`, without any test
runner or device-opening fixture.

To run the three-frame example on a selected Wayland display from this
checkout, use the optional hardware test runner.

```sh
tests/gpu-workspace.sh ./gpu-tests
(cd gpu-tests && blood build gpu.main --dev -o ./gpu-check)
./gpu-tests/gpu-check --window
```

The runner also supports `--capture` for the private output check,
`--fences` for sync_file and `--planes` for NV12 and DRM syncobj.
Only the last case opens the fixture devices. See [the native boundary](../SECURITY.md).

Create the window with `external_renderer: true`. Render at `app.size(id)`,
finish the writes and request an asynchronous import with `wldmabuf.create`.
On `Created`, call `app.present_buffer(id,buffer,size)?` with the actual
pixel dimensions used for the import. The SDK checks the proxy and the
reported size, stages the viewport and callback, then attaches, damages
and commits. The Wayland proxy itself does not expose the buffer size.

A false return leaves the frame unsubmitted. Check for close or resize
and retry when ready. The caller owns the buffer. The example destroys
each one-shot proxy after commit and never reuses its backing storage.
For reusable buffers, wait for release and any required fence before
writing again. A frame callback alone does not grant reuse. Keep
`prepare_external` for APIs such as Vulkan that perform their own commit.

## Software reference

Use the [SDK prerequisites](../README.md#quick-start), a C compiler,
Vulkan headers and loader with pkg-config metadata, and Mesa lavapipe.
On Fedora Linux x86-64 run from the checkout with Blood 0.0.28 on PATH.

```sh
./examples/headless-vulkan.sh
```

Set `LVP_ICD` to the absolute path of the lavapipe JSON if it differs from
`/usr/share/vulkan/icd.d/lvp_icd.x86_64.json`. The peer accepts only a CPU
device. It creates one VkSurfaceKHR and replaces the swapchain twice.

- Frames 1–2 use a 321 × 181 logical window at 125% and a 401 × 226 buffer.
- Frames 3–4 keep that window at 150% and use 482 × 272 buffers.
- Frame 5 changes the window to 640 × 360 at 100%.

The [compositor](../examples/scale_host/main.blood) verifies both logical
and buffer sizes, samples the first and last pixels before and after
composition, and closes the window. Expect
`five frames verified before and after composition`. Lavapipe uses SHM on
this compositor. This checks Vulkan presentation through Wayland WSI on
the CPU. The hardware check runs separately. Neither check links SGL.

## Vulkan ownership and order

1. Use the standard libwayland-backed SDK. Open an XDG window with
   `wlwindow.Options { external_renderer: true }`. The default remains
   SDK-managed SHM. The two presentation modes are exclusive per window.
2. Poll until `app.ready(id)`. Read `app.size(id)` for the swapchain
   extent and `app.logical_size(id)` for layout. Check the extent again
   after a scale change even if the logical size is identical.
3. To initialize a renderer before requesting a frame, use
   `app.connection.surface_handles(app.surface(id)?)?`. The connection
   checks the proxy owner, generation and interface. The two u64 values
   represent borrowed pointers on Linux x86-64. Use them as
   `wl_display *` and `wl_surface *` in VkWaylandSurfaceCreateInfoKHR.
4. Call `app.prepare_external(id)?` once just before presentation. It
   returns the same handles and stages viewport or integer scale, a frame
   callback and optional presentation feedback. The renderer attaches
   and commits via its presentation API. Do not call `app.present` or
   issue an extra surface commit. Poll for the next callback.
5. If presentation fails before committing, retry the pending frame with
   the same handles or tear down. Waiting for a callback from an uncommitted
   frame will stall. Stop renderer work, destroy swapchains and VkSurfaceKHR,
   then dismiss the window or close the app. Never disconnect, destroy or
   change the listener on borrowed objects. Raw addresses cannot be revoked.

The SDK keeps its existing libwayland link and requires the wl_shm global
during App initialization. The independent native wire transport does not
supply libwayland pointers. A host that requires dlopen-only loading still
needs a separate integration.
