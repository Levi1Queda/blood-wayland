# Cookbook

Short recipes for common tasks. The complete programs in this guide are extracted from the Markdown and built by `tests/verify.sh --release` against pinned package revisions. Run the assembly steps from [the echo guide](ECHO.md) first.

## List globals and bind one

`Connection.open()` uses `WAYLAND_DISPLAY` or `WAYLAND_SOCKET`. A roundtrip updates the registry. `bind` selects the lowest of advertised, generated and caller-supported versions.

```blood
namespace registry

pub fn main() needs { std.sys.Stdio } fails { wlgen.Error, std.sys.IoError } {
    provide { wlgen.Native } {
        let conn = wlgen.Connection.open()?
        defer conn.close()
        let _ = conn.roundtrip(1500)?
        for g in conn.globals() {
            std.sys.Stdio.write_out("${g.id} ${g.name} v${g.version}\n")?
            if g.name == "wl_compositor" {
                let compositor = conn.bind(g.id,wlgen.wl_compositor_interface(),4)?
                std.sys.Stdio.write_out("bound at v${compositor.version}\n")?
            }
        }
    }
}
```

Use the [registry inspector](../examples/inspect/main.blood) to query a live session.

## Send a typed request and decode the reply

The generated send helper checks the target interface and argument types. The typed decoder validates the event and releases the batch reference only after it is parsed. Close proxies with their generated destructor when done.

```blood
namespace cookbook_client

pub fn main() needs { std.sys.Stdio } fails { wlgen.Error, std.sys.IoError } {
    provide { wlgen.Native } {
        let conn = wlgen.Connection.open()?
        defer conn.close()
        let _ = conn.roundtrip(1500)?
        for g in conn.globals() {
            if g.name != "demo_echo_v1" { continue }
            let echo = conn.bind(g.id,wlgen.demo_echo_v1_interface(),1)?
            wlgen.demo_echo_v1_request_echo_send(mut conn,echo,7,"hello")?
            let replies = conn.dispatch(1500)?
            if replies.is_empty() { fail wlgen.Error.Timeout }
            let .Some(.Reply { arg_serial, arg_text }) = wlgen.demo_echo_v1_decode_event(conn,replies[0])? else { fail wlgen.Error.Protocol }
            std.sys.Stdio.write_out("$arg_serial $arg_text\n")?
            wlgen.demo_echo_v1_request_destroy_send(mut conn,echo)?
            let _ = conn.roundtrip(1500)?
            return
        }
        fail wlgen.Error.MissingGlobal
    }
}
```

Connect it to the server below with `WAYLAND_DISPLAY` set to the printed socket name and `WAYLAND_SOCKET` unset.

## Publish a global for one client

`publish_for` advertises and binds a global only for that exact client generation. Handle `.Connected` to learn the client, then flush. Check `.Disconnected` to remove private state; the SDK releases the resources.

```blood
namespace private_server

pub fn main() needs { std.sys.Stdio } fails { wlserver.Error, std.sys.IoError } {
    provide { wlserver.Native } {
        let server = wlserver.Server.open()?
        defer server.close()
        let socket = server.listen_auto()?
        std.sys.Stdio.write_out("$socket\n")?
        loop {
            for ev in server.dispatch(1000)? {
                match ev {
                    .Connected(client) => {
                        let _ = server.publish_for(client,wlserver.demo_echo_v1_interface(),1)?
                    }
                    .Request { target, .. } => {
                        match wlserver.demo_echo_v1_decode_request(server,ev)? {
                            .Some(.Echo { arg_serial, arg_text }) => {
                                if server.alive(target) {
                                    wlserver.demo_echo_v1_event_reply_send(mut server,target,arg_serial,move arg_text)?
                                }
                            }
                            _ => ()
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

Use `server.credentials(client)` when the application needs the peer PID, UID and GID. See [server integration](SERVER.md).

## Add a protocol

Point the assembler at the XML on both sides. The core protocol is included automatically.

```sh
./assemble.sh ./wlgen tests/echo.xml
./assemble.sh --server ./wlserver tests/echo.xml
```

Use `--catalog` output from the assembler to connect references between files. Interfaces must be unique across the input set. The [echo guide](ECHO.md) walks through the full pair, and [bindings](BINDINGS.md) covers enums, constructors, nullable objects and low-level helpers.

## Integrate an external poll loop

Use `prepare_read`, `flush`, `read_events`, `cancel_read` and `dispatch_pending` as described in [the loop guide](LOOP.md). The complete iteration is in [step.blood](../examples/poll/step.blood), compiled and exercised by the test suite. Always pair a successful prepare with exactly one read or cancel.

## Exchange DMA-BUF format tables

Encode a table on the server with `Server.dmabuf_table` and indices with `dmabuf_indices`. On the client, read the received file with `Connection.read_dmabuf_table`, close the descriptor, and resolve a tranche with `dmabuf_tranche`. Limits, 64-bit modifiers and error cases are in [the DMA-BUF guide](DMABUF.md); the multi-client test runs a full v4 feedback exchange.

## Read pixels from a SHM buffer

Validate the buffer with `Server.shm_buffer` and copy rows with `Server.read_pixels`. The reader accepts XRGB8888 and ARGB8888 and reports short reads instead of touching unmapped memory. The [headless server](../examples/headless-server/main.blood) verifies and releases a full frame.

## More examples

- [Window client](../examples/window/main.blood) and [headless server](../examples/headless-server/main.blood): xdg-shell, SHM pixels, resizes and buffers.
- [Echo server](../examples/echo-server/main.blood): descriptors, arrays, object transfer and socket pairs.
- [Self-testing client](../tests/consumer/main.blood): error cases and lifecycle checks.
