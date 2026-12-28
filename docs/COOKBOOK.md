# Cookbook

Short recipes for common tasks. `tests/verify.sh` builds the three programs against pinned Git packages and runs the echo pair on a private socket. The commands below run the recipes on their own.

## Run the recipes

From the SDK checkout, use the quick start toolchain. This builds the snippets as a temporary workspace and runs the echo pair. Expect `7 hello`. [Quick start requirements](../README.md#quick-start)

```bash
(
    set -euo pipefail
    unset BLOOD_DB
    root=$PWD
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    (cd scan && blood build scan.main --release -o "$work/wl-scan")
    WL_SCAN="$work/wl-scan" ./assemble.sh "$work/wlgen" tests/echo.xml
    WL_SCAN="$work/wl-scan" ./assemble.sh --server "$work/wlserver" tests/echo.xml
    cd "$work"
    echo 'Workspace { members: ["wlgen", "wlserver", "registry", "cookbook_client", "private_server"] }' > workspace.blood
    for name in registry cookbook_client private_server; do
        dep=wlgen
        if [[ $name == private_server ]]; then dep=wlserver; fi
        mkdir "$name"
        awk -v ns="$name" '
            /^```blood$/ { block=1; next }
            /^```$/ { block=copy=0 }
            block && $0=="namespace " ns { copy=1 }
            copy { print }
        ' "$root/docs/COOKBOOK.md" > "$name/main.blood"
        cat > "$name/package.blood" <<EOF
Package {
    name: "$name"
    entry: "$name.main"
    deps: [Dep { name: "$dep", allow_ffi: true }]
}
EOF
    done
    blood pkg lock
    for name in registry cookbook_client private_server; do
        blood build "$name.main" --release -o "$work/$name-bin"
    done
    timeout -k 2 10 "$root/tests/blood-pair.sh" "$work/private_server-bin" "$work/cookbook_client-bin"
)
```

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

The generated send helper checks the target interface and argument types. The typed decoder borrows the event and returns owned copies of its text and arrays. Use the generated destructor when the protocol provides one.

```blood
namespace cookbook_client

pub fn main() needs { std.sys.Stdio } fails { wlgen.Error, std.sys.IoError } {
    provide { wlgen.Native } {
        let conn = wlgen.Connection.open()?
        defer conn.close()
        let _ = conn.roundtrip(1500)?
        let echo = wlgen.demo_echo_v1_bind(mut conn,1,1)?
        wlgen.demo_echo_v1_request_echo_send(mut conn,echo,7,"hello")?
        let replies = conn.dispatch(1500)?
        if replies.is_empty() { fail wlgen.Error.Timeout }
        let .Some(.Reply { arg_serial, arg_text }) = wlgen.demo_echo_v1_decode_event(conn,replies[0])? else { fail wlgen.Error.Protocol }
        std.sys.Stdio.write_out("$arg_serial $arg_text\n")?
        wlgen.demo_echo_v1_request_destroy_send(mut conn,echo)?
        let _ = conn.roundtrip(1500)?
    }
}
```

The recipe runner gives both processes a private `XDG_RUNTIME_DIR` and connects the client to the server's printed socket. For a manual run, use the same private runtime directory for both processes, set `WAYLAND_DISPLAY` to that socket name and clear `WAYLAND_SOCKET`.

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

The assembler generates `catalog.blood` to connect references between files. Interfaces must be unique across the input set. The [echo guide](ECHO.md) walks through the full pair, and [bindings](BINDINGS.md) covers enums, constructors, nullable objects and low-level helpers.

## Integrate an external poll loop

Use `prepare_read`, `flush`, `read_events`, `cancel_read` and `dispatch_pending` as described in [the loop guide](LOOP.md). The complete iteration is in [step.blood](../examples/poll/step.blood), compiled and exercised by the test suite. Always pair a successful prepare with exactly one read or cancel.

## Exchange DMA-BUF format tables

Encode a table on the server with `Server.dmabuf_table` and indices with `dmabuf_indices`. On the client, read the received file with `Connection.read_dmabuf_table`, close the descriptor, and resolve a tranche with `dmabuf_tranche`. Limits, 64-bit modifiers and error cases are in [the DMA-BUF guide](DMABUF.md); the multi-client test runs a full v4 feedback exchange.

## Read pixels from a SHM buffer

Pass each dispatch event to `host.track_shm(event)?` before handling it. On a surface commit, look up the attached buffer with `host.shm_layout(buffer)?`. Read one row with `host.read_pixels` or copy a tightly packed area with `host.read_rect`. The [headless server](../examples/headless-server/main.blood) checks two pixels and releases the submitted buffer. See [pool ownership and pixel formats](SERVER.md#shared-memory).

## Consume the SDK from a compositor

Mar Morto is the maintainer's separate headless compositor prototype based on Maré. It uses the generated `wlserver` package. Its window test passed with the published 0.1.1 tag and the 0.1.2 candidate. The SDK client and an independent bwl client each opened at 640 × 360, resized to 768 × 432 and closed on request. [Original Maré compositor](https://github.com/Levi1Queda/mare)

![Two frames captured by Mar Morto from the SDK window at 640 × 360 and 768 × 432](mar-morto.gif)

These two frames came from the SDK client's shared memory before each buffer release. The animation holds each frame for 1.5 seconds to show the change in dimensions.

The compositor kept its SHM pool descriptors until the last buffer referencing each pool was destroyed. It could then release the descriptors through `close_fd`. The generated xdg-shell bindings carried configure serials and frame events.

To exercise the same package integration with the bundled examples, run `tests/verify.sh --release` in a checkout of this release. It builds the [headless server](../examples/headless-server/main.blood) and [window client](../examples/window/main.blood) as separate Git consumers and runs them over a private socket. The [distribution guide](DISTRIBUTION.md#use-a-release) shows how to export those package dependencies for another project.

## More examples

- [Window client](../examples/window/main.blood) and [headless server](../examples/headless-server/main.blood): xdg-shell, SHM pixels, resizes and buffers.
- [Echo server](../examples/echo-server/main.blood): descriptors, arrays, object transfer and socket pairs.
- [Self-testing client](../tests/consumer/main.blood): error cases and lifecycle checks.

## Desktop Ready recipes

- [Open and redraw a window](../examples/hello/main.blood). Copy the entire example with `./bwl init my-app --template app`.
- [Open two windows](../examples/multiwindow/main.blood). Run `--once` against Blood Desktop to present both windows and a popup, dismiss the popup, close the first window and check the second stays alive.
- [Wait for a one-shot timer](../examples/panel/main.blood) with `app.after(1,1000)?`. In the timer event arm, schedule the next tick only if still needed.
- [Pass a descriptor to the loop](../examples/desktop/nested.blood) with `app.watch(host.poll_fd())?`. Check server.has_pending before blocking.
- [Transfer text](../examples/clipboard/main.blood). The two-process fixture in [tests/clipboard.sh](../tests/clipboard.sh) uses a synthetic UTF-8 document on a private socket.
- [Inspect protocols](DEVTOOLS.md). Use `./bwl doctor --live` and `./bwl trace --interface wl_output --direction event --json` on a chosen display.
- [Build the desktop](COMPOSITOR.md), [draw via GLES](EGL.md) or [test native endpoints](NATIVE.md) in independent workspaces.
