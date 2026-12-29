# Desktop Ready architecture

The root workspace still builds the scanner alone. Assembly fixes the
protocol set before compiling. This avoids conditional compilation, keeps
the FFI grants auditable and lets a user regenerate only a client or only
a server. Connection and Server are linear owners. A proxy or resource
is a generation-checked reference to an owner, never a borrowed C pointer.
Use defer for teardown and errdefer for construction failures. Never store
a borrowed slice across a native callback. Polling and drawing happen
after the native dispatcher has returned.

## Design inputs

- [libwayland](https://wayland.freedesktop.org/docs/html/apb.html) owns the default socket and proxy queues. Pair successful prepare with exactly one read or cancel, including unrelated readiness. [wayland-rs](https://docs.rs/wayland-client/latest/wayland_client/) separates reading from typed dispatch. Blood returns owned batches and generated decoders, so an application can update its state without a reentrant callback borrowing it.
- [winit](https://docs.rs/winit/latest/winit/application/trait.ApplicationHandler.html) routes window events by ID. [GLFW](https://www.glfw.org/docs/latest/input_guide.html) offers waiting as well as polling. Use one connection, IDs per window, an absolute wake deadline, and redraw on demand. A frame callback schedules work. Only a buffer release permits reuse.
- [Smithay](https://docs.rs/smithay/latest/smithay/wayland/compositor/) models surface updates separately from client policy. [wlroots](https://wlroots.pages.freedesktop.org/wlroots/wlr/types/wlr_scene.h.html) gives scene nodes stacking, hit testing and damage. Keep the same order for rendering and input, traverse in reverse for hits. Make commit boundaries explicit. A software snapshot can release SHM immediately after copying but pays bandwidth.
- [Wayland wire format](https://wayland.freedesktop.org/docs/html/ch04.html) requires separate FD and byte queues. A partial read is not a malformed message. Keep the experimental implementation isolated from the default ABI.
- [Maré](https://github.com/Levi1Queda/mare) needs clipping across output boundaries, persistent column sizes, restored focus, layer surfaces and moving workspaces. Its DMA-BUF path also demonstrates why accepting a format says nothing about copies during composition. These are policy and hardware test cases.
- Mar Morto consumes a Git-pinned server, maps SHM and resizes from 640×360 to 768×432. Preserve object snapshots, FD lifetimes and independent builds. [Wpet](https://github.com/Levi1Queda/Wpet) needs overlay margins, nonrectangular input, ARGB, output scale, frame callbacks and xdg fallback. Neither consumer is a build dependency. The bundled [layer-shell XML](../protocols/wlr-layer-shell-unstable-v1.xml) retains the [upstream notice](https://github.com/swaywm/wlr-protocols/blob/b010a03648b88d143236de193bddbfea0c08bc84/unstable/wlr-layer-shell-unstable-v1.xml).

The v0.1.3 tag predates the mapped and sealed swapchain, input validation
and registry helpers on main. Compare benchmarks against both where
possible. See the [0.1.6 verification log](RELEASE.md) for tested paths and limitations.

## Package boundaries

The [signature index](API.md) is regenerated from assembled packages by
`scripts/api.sh`. The generated client and server each own their ABI
storage and FFI grants. wlinput depends on wlgen. wlwindow depends on
wlgen, wlinput and wlrender. The software canvas has no Wayland dependency.
wlcompositor depends on wlserver alone. The nested example connects
wlcompositor to wlwindow. The XKB and EGL services are separate options.
wldmabuf uses a wlgen bundle assembled with the two Linux XML extensions.
wlnative consumes scanner metadata and operates on private Unix sockets.
Setting `SDK_NATIVE_WINDOW=1` adds the native window API to wlwindow and
enables its dependency on this transport. The ordinary App stays on wlgen.
`SDK_NATIVE_WINDOW=only` omits the libwayland client packages entirely.

The compositor accepts policy changes before refresh, exposes scene and
damage snapshots and separates rendering from presentation. A future
DRM/KMS output owner would drive pollable device events and acknowledge
frames when its backend accepts them, while retaining image storage until
release. The existing software compositor copies SHM. A future GPU renderer
would need to track imported images separately, intersect format/modifier
preferences and manage acquire and release fences without assuming SHM
lifetimes. No GPU composition or physical modesetting backend is selected
by the current framework. The native transport is a separate API while
its queue semantics and object lifetime rules remain experimental.

## Privileged extensions

The compositor requires the server protocol catalog at assembly. Publishing
cross-client globals remains a policy decision. The private demo enables
workspace activation and window metadata, while an embedded Desktop
keeps both off by default. A security context is issuer-supplied metadata.
[Broker](EXTENSIONS.md) grants are per client. Treat the authentication
and authorization decisions as part of the embedding application.
The [experimental transport](NATIVE.md) keeps registry, descriptor and
constructor operations on its general decoder. The packed path is limited
to stateless numeric messages and a single optional trailing span.
