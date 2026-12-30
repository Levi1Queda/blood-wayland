# Optional EGL renderer and Blood Cube

`wlegl` draws a static triangle mesh with application-supplied GLSL ES shaders. It creates an offscreen EGL pbuffer, renders with depth testing, reads the pixels into Blood, flips them vertically and swaps red and blue for Wayland. [Blood Cube](../examples/cube/main.blood) submits those pixels through `wlwindow.App.present` and its SHM swapchain. This path includes GPU readback and a CPU copy. The default SDK builds without EGL.

![Blood Cube rendered with GLES and captured from a private Cage display](../examples/cube/cube.png)

For hardware presentation without client pixel readback, see the
[DMA-BUF window example](EXTERNAL-RENDERER.md#present-a-buffer-from-blood).
It uses the same renderer with `draw_gpu`, `export_dmabuf` and
`App.present_buffer`.

## Run the demo

Use Linux x86-64, Blood 0.0.23 and the [SDK prerequisites](../README.md). For this optional build, the system needs EGL 1.5, the GLESv2 library, linkable development files, and a driver supporting the Mesa surfaceless platform and ES 2 pbuffers. Choose a new workspace directory.

```sh
scripts/sdk.sh ./cube-sdk cube
(cd cube-sdk && blood build cube.main --release -o ./blood-cube)
./cube-sdk/blood-cube --probe
./cube-sdk/blood-cube
```

The probe renders two poses at 720×480 without a Wayland display. It checks opaque pixels and a change at the center. A new, unused path as the second argument writes the first frame as raw BGRA, for example `--probe /tmp/frame.bgra`. Run without arguments in a Wayland session for the animated window. Space or left-click pauses and resumes, scrolling tilts the cube and Escape exits. The example requests presentation feedback where advertised. The animation follows frame callbacks and the swapchain's readiness. It recalculates the physical pixel dimensions after resize or scale changes.

The renderer name on stderr comes from `GL_RENDERER`. On Mesa, set `LIBGL_ALWAYS_SOFTWARE=1` to request software GLES. The window switches to a simpler [Blood scanline rasterizer](../examples/cube/software.blood) if EGL initialization or drawing fails. Use `BLOOD_CUBE_SOFTWARE=1` to select it explicitly or `BLOOD_CUBE_REQUIRE_EGL=1` to fail on graphics errors. Both settings together are invalid. The binary still requires its linked EGL and GLES libraries to load. Offscreen probes always require EGL.

## Use the renderer directly

Copy [render/egl](../render/egl) into a workspace as `wlegl` and add `Dep { name: "wlegl", allow_ffi: true }` to the application. Only the optional [DMA-BUF probe](#dma-buf-snapshots) needs indirect calls.

```blood
namespace triangle

pub fn main() fails { wlegl.Error } {
    provide { wlegl.Native } {
        let positions: Vec<f32> = [
            -1.0,-1.0,0.0, 0.0,0.0,1.0, 0.0,0.0,
             1.0,-1.0,0.0, 0.0,0.0,1.0, 1.0,0.0,
             0.0, 1.0,0.0, 0.0,0.0,1.0, 0.5,1.0
        ]
        let vertex = "attribute vec3 a_position; void main(){gl_Position=vec4(a_position,1.);}"
        let fragment = "precision mediump float; void main(){gl_FragColor=vec4(1.,0.,0.,1.);}"
        let r = wlegl.Renderer.open(320,180,vertex,fragment,positions)?
        defer r.close()
        r.draw(0.0)?
        assert std.bytes.load_u32_le(r.bytes(),(90*320+160)*4) == 0xffff0000
    }
}
```

The vertex layout is eight consecutive `f32` components for `a_position.xyz`, `a_normal.xyz` and `a_uv.xy`. A nonempty mesh must contain complete triangles and at most 8,388,608 components. Sources are trusted, NUL-free strings up to 1 MiB each. Shader or link errors carry up to 1,023 bytes of driver diagnostics. The optional `vec4 u_frame` uniform receives width, height and the two arguments to `draw(time,control)`. Control defaults to zero. See the [cube shaders and mesh](../examples/cube/scene.blood).

Keep one renderer on its owning thread and give it exclusive use of the surfaceless display. Opening with an existing current EGL context fails. Closing destroys the renderer's resources and terminates its EGL display. Reuse the context, program and vertex buffer with `resize(width,height)`. Dimensions must be positive, at most 8,192 each and at most 16,777,216 pixels together. The driver can impose lower limits. `bytes()` borrows tightly packed top-down BGRA storage until the next mutation. For opaque windows write alpha 1 in the shader. A transparent surface requires premultiplied output.

## DMA-BUF snapshots

The separate [extension API](../render/egl/dmabuf.blood) requires `wlegl.Extensions` alongside `wlegl.Native`. Blood 0.0.23 requires `ffi: Ffi {}` on the application and `provide { std.Unsafe }` around the extension service because the private entry points use `eglGetProcAddress` and `@indirect`. The [isolated snapshot test](../tests/egl_snapshot/main_tests.blood) keeps this privilege out of the shipped Cube example.

- `formats()` and `modifiers(fourcc)` query EGL import support. A modifier retains its full 64-bit value and `external_only` flag. Each list is limited to 1,024 entries. These are driver capabilities. The compositor advertises its own [Wayland feedback](DMABUF.md).
- After a successful draw, `export_dmabuf()` copies the pbuffer to a texture, waits with `glFinish`, creates a preserved EGL image and exports a single-plane snapshot through `EGL_MESA_image_dma_buf_export`. The linear `DmaBuf` owns a close-on-exec fd. Read width, height, fourcc, stride, offset and modifier via the corresponding methods before `close()` or `take_fd()`. The latter consumes the snapshot and returns an owned `std.os.Fd`. Texture row zero is at the bottom.
- `read_dmabuf(snapshot)` borrows a snapshot exported by this API, imports it through `EGL_EXT_image_dma_buf_import`, binds it through `GL_OES_EGL_image`, checks framebuffer completeness and reads top-down BGRA. `DRM_FORMAT_MOD_INVALID` selects implicit layout. Explicit modifier attributes require `EGL_EXT_image_dma_buf_import_modifiers`.
- The experiment covers private, same-device snapshots only. This standalone probe does not send the image to a Wayland peer. See the separate explicit sync test below. The window always uses SHM. Driver extension strings alone cannot establish successful import or export.

## Verification

```sh
tests/egl.sh --release
tests/egl.sh --release --headless --dmabuf
tests/egl.sh --release --capture /tmp/blood-cube.png
```

The base command checks four tests, lint, build and offscreen pixels under the default driver and requested software GLES. `--headless` uses isolated Cage with Pixman, checks a required EGL frame, the Blood fallback and four animation callbacks. `--capture` additionally needs grim and an unused output path. The demo's `--once` exits after a frame callback. `--capture` announces that frame and waits for a byte on stdin before closing. `--dmabuf` also builds and runs the separate snapshot test and fails if driver import or export is unavailable.

On the development host, Blood 0.0.23 passed these release checks with runtime scrubbing. Both AMD Radeon Graphics (radeonsi, Renoir, ACO) and llvmpipe (LLVM 23.1.6) rendered the two offscreen poses. The screenshot above is a 1280×720 Cage capture of the EGL path. A separate check disabling GLVND vendor discovery produced the same captured pixels as the forced Blood fallback.

The [DMA-BUF snapshot test](../tests/egl_snapshot/main_tests.blood) also passed with both drivers on this host. AMD listed 71 formats and 10 modifiers for ABGR8888 and exported an implicit layout. A separate run with `LIBGL_ALWAYS_SOFTWARE=1` listed 76 formats and one ABGR8888 modifier with llvmpipe, which exported linear layout. Both snapshots were 320×180 ABGR8888 with stride 1,280 and offset zero. All 230,400 imported bytes matched the first readback and matched again after rendering a different pose.

## Explicit sync over a private Wayland connection

The separate [GPU integration program](../tests/gpu/main_tests.blood) runs
`tests/gpu.sh --release`. It requires the native fence extension and the
linux-dmabuf and linux-explicit-synchronization XMLs. The test uses both
libwayland endpoints on one thread. It renders two solid bands with
`draw_gpu`, which leaves the CPU pixel vector unchanged. `export_fenced`
copies the pbuffer into a texture, exports the image and returns a linear
acquire FD without the ordinary glFinish. `Renderer.fence` creates a native
EGL sync object, flushes and duplicates a close-on-exec sync_file. The
bounded CPU wait `wait_fence` consumes its FD as specified by
[EGL_ANDROID_native_fence_sync](https://registry.khronos.org/EGL/extensions/ANDROID/EGL_ANDROID_native_fence_sync.txt).

The [wldmabuf](../render/dmabuf/) client helpers match advertised
fourcc/modifier pairs in remote preference order, submit ordered planes
through asynchronous params creation, then associate an acquire fence and a
per-commit release object with a surface. Destroy the params object on both
Created and Failed. Failed is an opportunity to retry with SHM. The caller
owns the synchronization object and must pair it with its original surface.

The peer adopts the received single-plane RGB FD, waits for the acquire
fence, imports the image with EGL, checks all 230,400 bytes, and returns a
release fence that the client waits on. The producer and consumer share
a context in this test. No universal cross-device support follows.
`DmaBuf.from_rgb` consumes a trusted negotiated FD, checks dimensions and
layout bounds, and leaves driver validation to EGL. The protocol builder
accepts up to four planes. This sync_file test uses single-plane
ABGR8888. The visible Cube and Desktop examples continue to use SHM.

## NV12 and DRM syncobj timelines

The optional 0.1.8 packages support linear NV12 import and explicit
acquire and release points over a private Wayland connection. Assemble
them with the installed protocol XMLs and the existing EGL/GLES libraries.

```sh
SDK_GPU=1 scripts/sdk.sh ./gpu-sdk
tests/planes.sh --check
tests/planes.sh --release
```

The offline check runs layout, point encoding and format negotiation
tests. The hardware run needs Linux x86-64, a timeline-capable
`/dev/dri/renderD128`, `/dev/udmabuf` for fixture allocation, and a driver
with EGL DMA-BUF modifier import, external OES textures and Android native
fences. The kernel must support importing sync_file fences at timeline
points. These device requirements apply only to the integration test.

### Buffer layout and ownership

The [fixture](../tests/planes/main.blood) sends two distinct DMA-BUF FDs
with `wldmabuf.create`. For linear NV12 the builder checks that there are
two planes, each stride covers its samples and the last row fits the
32-bit layout. The first plane is Y. The second stores interleaved UV
with half the row count. Layout checks cannot validate the physical
allocation behind a descriptor.

On receipt, pass each trusted descriptor to `wlegl.VideoPlane.adopt` and
defer its `close`. For planes sharing one allocation use separate
duplicates with their own offsets. Use `Renderer.draw_nv12(y,uv)` with
a matching even pbuffer size. It borrows both planes, requests limited
range BT.601, and treats row zero as the top edge. The renderer caches
its video shader and vertex buffer and restores the application pipeline.
Use `readback()` only when CPU access to the latest frame is needed.
Other YUV formats, tiled modifiers and arbitrary color spaces remain
outside the tested path.

### Synchronization

1. Negotiate `wp_linux_drm_syncobj_manager_v1` and create one sync surface
   for a manually committed wl_surface. Keep this separate from driver-owned
   Vulkan/EGL window commits and the older explicit sync protocol.
2. Use `wlsync.Timeline.create` with a fresh open of the render node.
   `publish` imports the timeline into the Wayland connection. On the
   compositor side `Timeline.adopt` takes another fresh open and the
   received opaque syncobj FD. Close both timelines and destroy their
   protocol objects when done.
3. Set both `wlsync.Point` values with `wlsync.set_points` before the
   buffer commit. Use a separate timeline per independently reusable
   buffer. On one timeline the acquire value must precede release.
   The helper checks identical proxies. Callers must also avoid aliasing
   one underlying timeline through several proxies.
4. Signal completed CPU work with `signal`, or submit a GPU sync_file
   with `import_fence`. The latter consumes the FD even on error. Wait
   for acquire before sampling, then submit the GPU completion fence
   to the release point. A bounded `wait` returns false on timeout.
   Reuse the storage only after the release point completes.

The fixture drives both ends on one thread. It verifies that waits time
out before submission, uses points above 2³², checks every pixel of the
128 × 64 image and switches between NV12 and the ordinary shader.
This tests kernel timelines, wire requests and EGL import. The software
desktop compositor does not advertise a general GPU backend.
