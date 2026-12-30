# Protocol and backend coverage

The scanner matched 64 installed, bundled and fixture XML files in three modes.
Generating an interface says nothing about which globals a compositor
publishes. Check the live registry and negotiate before sending requests.

| Area | Evidence in this tree | Limit |
| --- | --- | --- |
| Core, SHM, xdg-shell | Default and native clients on private peers, Weston and Cage. Multiple toplevels and a positioned popup on Blood Desktop | wlwindow requires compositor v4, SHM and an appropriate shell. Popup grabs are outside the convenience API |
| Scale and viewport | [Native client and compositor](INTEROP.md#native-client-scaling) verify 125%, 150% and 100% with raw and composed pixels. [Private extension peer](../tests/window_sdk/) checks 125% and 150%, odd sizes and physical pointer coordinates | Preferred integer surface scale or entered output fallback. No physical multi-monitor hotplug qualification |
| xdg-decoration | Private server mode negotiation, drawn client controls on the multiwindow example | Compositor policy controls maximize, minimize, fullscreen and interactive moves |
| wlr-layer-shell v4 | Panel and Wpet overlay on the nested desktop, XDG fallback in Wpet | Bundled XML retains its upstream notice. One primary output for layers. Additional virtual outputs for toplevels |
| wl_seat | Private keyboard, pointer and simultaneous touch IDs, device recreation and touch cancellation | App follows one seat. Use wlinput.Seat for independent bindings |
| XKB and text-input-v3 | XKB 1.13.1 BR ABNT2, US, compose, Unicode. Private IME enter, preedit and commit, invalid UTF-8 ranges | No live input-method engine or complex-script shaping test |
| Cursor shape, pointer constraints, relative pointer, gestures | Private requests and events for hiding, shapes, lock, confinement and deltas. Client and server fixtures verify swipe, pinch and hold | No physical touchpad, touchscreen or stylus certification |
| Clipboard and DnD | Independent clients verify 393,216 bytes. Private extension peer sends primary and a copy drop, rejects invalid UTF-8, retries and cancels a source drag. Pipe cancellation and FD reuse checks | Client convenience API handles UTF-8 only. Drag initiation has no external interoperability proof. Compositor implements core selection and opt-in privileged data control |
| presentation-time | Actual 256-frame [Cage series](PERFORMANCE.md) plus private presented/discarded fixtures | Headless timestamps do not establish physical latency |
| linux-dmabuf-v1 | v4 feedback and tranche fixtures, EGL single-plane export/import, [AMD GPU presentation](EXTERNAL-RENDERER.md) with Vulkan and GLES on Cage | [Two-plane linear NV12](EGL.md#nv12-and-drm-syncobj-timelines) verified separately. No direct scanout or general GPU compositor |
| linux-explicit-synchronization | Private acquire and release sync_file FDs, EGL native fence waits on AMD | The Vulkan test uses driver-managed synchronization |
| linux-drm-syncobj-v1 | [Opaque FD import and GPU release](EGL.md#nv12-and-drm-syncobj-timelines) on an AMD render node with 64-bit timeline points | Optional wlsync package. Private protocol peer only |
| Native transport | [Wire validation and interop](NATIVE.md) via libc sockets. No libwayland in the native test endpoint | Experimental, manual protocol semantics, fixed queue and ID limits |
| ext-workspace-v1 and ext-foreign-toplevel-list-v1 | Four persistent workspaces, activation on commit, mapped handles, metadata updates and observer quotas | Opt-in for trusted sockets. No workspace creation or removal. Foreign control uses a separate grant |
| xdg-dialog-v1 and xdg-toplevel-tag-v1 | Parented modal hints, duplicate rejection, tags and descriptions | Applications own modal input policy |
| security-context-v1 | [Private manager, listener lifetime, scoped identity and FD checks](EXTENSIONS.md) | Separate broker. The shell authenticates issuers and decides access |
| wlr output management and power v1 | [Two virtual monitors](../tests/compositor/management.blood), independent presentation, test/apply, stale cancellation, power, hotplug and rendering | Fixed modes. No physical device control |
| wlr foreign toplevel management v2 | Per-client window grants, state, minimize, maximize and restore | Floating policy. No taskbar rectangle animation |
| xdg-foreign-v2 | Two private clients export, import, parent and revoke a mapped toplevel | Requires explicit grants |
| ext-data-control-v1 | Private clipboard and primary selection transfers with wl-clipboard 2.3.0 | Trusted clients only |
| Custom XML | [Scanner](SCANNER.md) and [bwl](DEVTOOLS.md) validate, compare, generate and lock custom files | Use trusted XML. No DTD expansion |

The [client list](../protocols/client.list) is relative to the installed
wayland-protocols package. The SDK also adds core and the bundled wlr XML files. The
compositor bundle adds core and those same wlr files to [server.list](../protocols/server.list). Optional GPU tests
assemble a smaller independent package. See [wlcompositor](COMPOSITOR.md)
for exact global versions and unsupported requests.
