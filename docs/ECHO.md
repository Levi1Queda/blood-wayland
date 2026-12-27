# A private echo protocol

Run the assembly commands from the repository root using the [quick start tools](../README.md#quick-start). The assembler builds the scanner automatically. Both packages use the same [protocol XML](../tests/echo.xml).

## Build a server package

```sh
./assemble.sh --server ./wlserver tests/echo.xml
(cd wlserver && blood check)
```

The output includes the core protocol and every XML passed to the assembler. A workspace dependency needs `Dep { name: "wlserver", allow_ffi: true }`. External Git consumers also grant `allow_callbacks: ["wlserver_connect","wlserver_disconnect","wlserver_bind","wlserver_request","wlserver_release","wlserver_global_filter","wlserver_timer","wlserver_signal","wlserver_fd"]`. See [the example manifest](../examples/echo-server/package.blood) and [Git consumer builds](../tests/verify.sh).

Save this as `main.blood` in a `demo` package using the example manifest. The server prints a socket name and serves echo version 1 until a client disconnects. The [complete echo example](../examples/echo-server/main.blood) also handles v2 descriptors and connected sockets.

```blood
namespace demo

pub fn main() needs { std.sys.Stdio } fails { wlserver.Error, std.sys.IoError } {
    provide { wlserver.Native } {
        let server = wlserver.Server.open()?
        defer server.close()
        let _ = server.publish(wlserver.demo_echo_v1_interface(),1)?
        let socket = server.listen_auto()?
        std.sys.Stdio.write_out("$socket\n")?
        loop {
            for event in server.dispatch(1000)? {
                match event {
                    .Request { target, opcode, args } if opcode == wlserver.demo_echo_v1_request_echo_opcode => {
                        if server.alive(target) {
                            server.send(target,wlserver.demo_echo_v1_event_reply_opcode,args)?
                        }
                    }
                    .Disconnected(_) => return
                    _ => ()
                }
            }
            server.flush()
        }
    }
}
```

For several protocols, dispatch on `server.interface_name(target)?` **and** opcode. Opcodes are local to the interface and direction.

### Server lifetime and events

See [server integration](SERVER.md) for credentials, per-client globals, fatal protocol errors, timers, signal masks and descriptor watches.

- [Server.open](../server/server.blood) creates a display. `listen_auto()` selects an unused socket in `XDG_RUNTIME_DIR`. `attach(fd)` consumes an already connected Unix socket. Use `next_serial()` for display serials.
- `publish(interface, version)` returns a distinct global handle. `remove(global)` withdraws the advertisement. Existing resources keep working. Removed global metadata stays allocated until server shutdown to handle in-flight binds.
- `dispatch(timeout_ms)` services the event loop on the calling thread. It delivers pending lifecycle events first. Zero means nonblocking. An idle timeout produces an empty batch. Call `flush()` after sending replies. In an external loop, call `dispatch(0)` while `has_pending()` is true or when `poll_fd()` becomes readable. Never read from or close that borrowed fd.
- Batches contain `.Connected`, `.Bound`, `.Request`, `.Released`, `.Disconnected` and `.Ready`. Resource handles are snapshots tied to the server, client and object generation. A peer can destroy a resource in the same batch. Check `alive(resource)` before answering. Handle release and disconnect independently when cleaning up application state.
- Request constructors register typed `new_id` objects during the callback, before subsequent requests can refer to them. Read the new object from `.Object(resource)`. Use `send` for ordinary events or `spawn` for an event creating one object, omitting the new ID from the argument list. XML destructors invalidate handles automatically. Use `destroy` or `disconnect` for explicit teardown.
- The server owns incoming descriptors until `close_fd`, `take_fd` or server shutdown. Release them even if the sending client has disconnected. Outgoing descriptors remain yours. Use `read_at` to inspect a seekable file without changing its offset.
- For application-managed SHM pools, [shm_buffer](../server/shm.blood) validates signed geometry, stride, offset and declared pool extent for ARGB8888 and XRGB8888. Keep the borrowed file alive while buffers reference it. `read_pixels` copies complete pixels from a single row using `pread`. Treat short reads as failed submissions and discard the destination on error. The [headless server](../examples/headless-server/main.blood) demonstrates this path.
- The application implements protocol semantics, such as configure acknowledgments and buffer ownership. A sync barrier can complete before application-level replies from a batch. Wait for each expected event with a deadline.

## Build a client package

```sh
./assemble.sh ./wlgen tests/echo.xml
(cd wlgen && blood check)
```

The output directory must be new. To use xdg-shell, pass `"$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"` as another argument. Include XML for all referenced interfaces. The generated catalog connects interface tables in two passes so file order and cycles are supported. Missing and duplicate interfaces fail assembly.

The assembler copies the runtime template from [client/](../client/) and generates bindings for the system core XML and each additional XML argument. Use the resulting directory as the package. A local workspace dependency needs `Dep { name: "wlgen", allow_ffi: true }`. For an external Git package, also approve `allow_callbacks: ["wlgen_dispatch"]` on the dependency. See the [external build test](../tests/verify.sh).

Run this `client` package with `WAYLAND_DISPLAY` set to the socket name printed by the server above and `WAYLAND_SOCKET` unset. For an explicit display name in code, use `Connection.open_named(socket)`. The private global exists only when the server implements the example protocol.

```blood
namespace client

pub fn main() fails { wlgen.Error } {
    provide { wlgen.Native } {
        let conn = wlgen.Connection.open()?
        defer conn.close()
        let _ = conn.roundtrip(1500)?
        for g in conn.globals() {
            if g.name == "demo_echo_v1" {
                let echo = conn.bind(g.id, wlgen.demo_echo_v1_interface(), 2)?
                wlgen.demo_echo_v1_request_echo_send(mut conn,echo,1,"hello")?
                let replies = conn.dispatch(1500)?
                if replies.is_empty() { fail wlgen.Error.Timeout }
                let reply = replies[0]
                if reply.source != echo || reply.opcode != wlgen.demo_echo_v1_event_reply_opcode
                    || reply.args[0] != wlgen.Value.Uint(1) || reply.args[1] != wlgen.Value.Text("hello") {
                    fail wlgen.Error.Protocol
                }
                wlgen.demo_echo_v1_request_destroy_send(mut conn,echo)?
                let _ = conn.roundtrip(1500)?
                return
            }
        }
        fail wlgen.Error.MissingGlobal
    }
}
```

- A roundtrip sends a sync request, updates the registry and returns events dispatched through that barrier. It does not guarantee an asynchronous server will already have replied. A failed barrier invalidates the connection. Close it and reconnect.
- Binding selects the lowest of advertised, generated and caller-supported versions. A removed global cannot be bound again. Existing handles remain valid until destruction or disconnect. A request introduced after the negotiated version fails locally.
- Use `dispatch(timeout_ms)` to wait for a batch without issuing a sync request. An idle timeout returns an empty batch and keeps the connection open.
- [Typed objects](../client/objects.blood) carry a connection identity and slot generation. Use `construct(parent, opcode, args)` for a statically typed constructor. Omit the new_id slot. Use `send` for other requests. Incoming object references and server-created objects arrive as `.Object(proxy)`. A destructor invalidates earlier copies. Dynamic new_id is supported through registry binding only.
- Arrays arrive as owned `.Array(Vec<u8>)`. Text, object and array arguments accept `.Null` when the signature permits it. Decode array elements according to the specific protocol.
- [Descriptors](../shared/files.blood) belong to one connection. `memory_file(bytes)` creates a Linux memfd. `adopt_fd` consumes an owned Blood file descriptor. Submit the resulting handle through `.Fd(file)`. The caller can use `close_fd` immediately after sending. For received handles, call `take_fd` to transfer ownership to a Blood `std.os.Fd`, or `close_fd` to release them. Closing the connection cleans up unclaimed slots.
- Client code still decides when to respond to events, which buffer format to choose and how to interpret arrays and protocol-specific enums. A generated signature alone does not verify compositor support.

Both high-level packages reject outgoing messages above libwayland 1.26’s 4096-byte limit with `.Argument` before submission. This includes the header, lengths, string terminators and four-byte padding. File descriptors travel separately.
