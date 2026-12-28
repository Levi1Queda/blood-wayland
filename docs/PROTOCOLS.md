# Protocol and backend coverage

The scanner matched 60 installed and fixture XML files in three modes.
Generating an interface says nothing about which globals a compositor
publishes. Check the live registry and negotiate before sending requests.

| Area | Evidence in this tree | Limit |
| --- | --- | --- |
| Core, SHM, xdg-shell | Default and native clients on private peers, Weston and Cage. Multiple toplevels and a positioned popup on Blood Desktop | wlwindow requires compositor v4, SHM and an appropriate shell. Popup grabs are outside the convenience API |
| Scale and viewport | [Private extension peer](../tests/window_sdk/) checks 125% and 150%, odd sizes and physical pointer coordinates | Preferred integer surface scale or entered output fallback. No physical multi-monitor hotplug qualification |
| xdg-decoration | Private server mode negotiation, drawn client controls on the multiwindow example | Compositor policy controls maximize, minimize, fullscreen and interactive moves |
| wlr-layer-shell v4 | Panel and Wpet overlay on the nested desktop, XDG fallback in Wpet | Bundled XML retains its upstream notice. One software output in wlcompositor |
| wl_seat | Private keyboard, pointer and simultaneous touch IDs, device recreation and touch cancellation | App follows one seat. Use wlinput.Seat for independent bindings |
| XKB and text-input-v3 | XKB 1.13.1 BR ABNT2, US, compose, Unicode. Private IME enter, preedit and commit, invalid UTF-8 ranges | No live input-method engine or complex-script shaping test |
| Cursor shape, pointer constraints, relative pointer, gestures | Private requests and events for hiding, shapes, lock, confinement and deltas. Client and server fixtures verify swipe, pinch and hold | No physical touchpad, touchscreen or stylus certification |
| Clipboard and DnD | Independent clients verify 393,216 bytes. Private extension peer sends primary and a copy drop, rejects invalid UTF-8, retries and cancels a source drag. Pipe cancellation and FD reuse checks | Client convenience API handles UTF-8 only. Drag initiation has no external interoperability proof. Compositor implements core selection only |
| presentation-time | Actual 256-frame [Cage series](PERFORMANCE.md) plus private presented/discarded fixtures | Headless timestamps do not establish physical latency |
| linux-dmabuf-v1 | v4 feedback and tranche fixtures, EGL single-plane export/import, private v3 modifier announcement and transfer | No general multi-plane GPU import, direct scanout or compositor GPU backend |
| linux-explicit-synchronization | Private acquire and release sync_file FDs, EGL native fence waits on AMD | No DRM syncobj timeline or Vulkan renderer |
| Native transport | [Wire validation and interop](NATIVE.md) via libc sockets. No libwayland in the native test endpoint | Experimental, manual protocol semantics, fixed queue and ID limits |
| ext-workspace-v1 and ext-foreign-toplevel-list-v1 | Four persistent workspaces, activation on commit, mapped handles, metadata updates and observer quotas | Opt-in for trusted sockets. No create/remove or foreign management |
| xdg-dialog-v1 and xdg-toplevel-tag-v1 | Parented modal hints, duplicate rejection, tags and descriptions | Applications own modal input policy |
| security-context-v1 | [Private manager, listener lifetime, scoped identity and FD checks](EXTENSIONS.md) | Separate broker. The shell authenticates issuers and decides access |
| Custom XML | [Scanner](SCANNER.md) and [bwl](DEVTOOLS.md) validate, compare, generate and lock custom files | Use trusted XML. No DTD expansion |

The [client list](../protocols/client.list) is relative to the installed
wayland-protocols package. The SDK also adds core and layer shell. The
compositor bundle adds core and layer shell to [server.list](../protocols/server.list). Optional GPU tests
assemble a smaller independent package. See [wlcompositor](COMPOSITOR.md)
for exact global versions and unsupported requests.
