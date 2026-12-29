# Experimental native Wayland transport

`wlnative` implements both ends of a Wayland connection in Blood on little-endian Linux x86-64. It uses libc for Unix sockets, ancillary data and memory copies. The assembled package has no C sources, callbacks or libwayland linkage. Use it to test wire protocols and build private peers. The main SDK still uses `wlgen` and `wlserver`, whose typed APIs and event loops are separate.

## Build and run

From the repository root, generate a fresh package for the core protocol and any trusted extensions. The assembler uses `pkg-config` to locate the core XML by default. Specify `WAYLAND_XML=/absolute/path/to/wayland.xml` to supply it directly. The adapter [metadata.awk](../native/metadata.awk) groups the raw scanner constants by interface, direction and opcode. The scanner's catalog resolves cross-file references. Protocol notices stay in the generated files.

```sh
./assemble.sh --native ./wlnative tests/echo.xml
tests/native.sh --dev
BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 tests/native.sh --release
```

The test suite needs the system development files, `wayland-scanner`, `wayland-protocols`, a C compiler, `ldd`, `timeout` and Linux procfs. Only the independent peers link libwayland. The test script uses a temporary Blood workspace, a private socket directory and socket pairs.

For a local workspace, add the generated directory and your application to `members`. Give the application `Dep { name: "wlnative", allow_ffi: true }`. The following program sends a core sync request, replies on the server, then verifies the callback and the ID acknowledgement. Pass an unused absolute socket path in a private directory as the first argument. Remove the directory after both endpoints and the listener close.

```blood
namespace nativehello

pub fn main() needs { std.sys.Env } fails { wlnative.Error } {
    provide { wlnative.Native } {
        let listener = wlnative.Listener.open(std.sys.Env.arg(0) ?? "")?
        defer listener.close()
        let client = wlnative.Connection.connect(std.sys.Env.arg(0) ?? "")?
        defer client.close()
        let server = listener.accept()?
        defer server.close()
        let display = client.display()
        let callback = client.construct(display,wlnative.wl_display_request_sync_opcode,[])?
        assert client.flush()?
        let .Some(request) = server.dispatch(500)? else { fail wlnative.Error.Protocol }
        let .New(resource) = request.args[0] else { fail wlnative.Error.Protocol }
        server.send(resource,wlnative.wl_callback_event_done_opcode,[.Uint(42)])?
        assert server.flush()?
        let .Some(done) = client.dispatch(500)? else { fail wlnative.Error.Protocol }
        assert done.source == callback && !client.alive(callback)
        let .Some(ack) = client.dispatch(500)? else { fail wlnative.Error.Protocol }
        assert ack.source == display && ack.args[0] == wlnative.Value.Uint(callback.id)
    }
}
```

See the [native pair](../tests/native/pair.blood), [both echo endpoints](../tests/native/main.blood) and [xdg-shell client](../tests/native/window.blood) for complete public API consumers. The window client uses an application-owned memfd and constructs the SHM pool and buffer through the wire API.

## Connections and messages

- `Listener.open(path)` binds and listens on an absolute filesystem path of at most 107 bytes. Use a user-owned directory with mode 0700. The caller owns path cleanup. No existing socket is unlinked. Poll `listener.poll_fd()` for input and accept until `.WouldBlock`. Each accepted connection has independent state.
- `Connection.connect(path)` opens a client. `Connection.open_fd(move fd,.Client)` or `.Server` consumes a connected AF_UNIX stream, including on failure. Display environment variables, authentication and global publication policy belong to the application.
- `display()` starts at ID 1. `construct(target,opcode,args)` supplies the single new ID in its XML slot. Omit that argument. `send(target,opcode,args)` queues a non-constructor. The role selects requests or events. Both operations validate the target, negotiated version, argument kinds, nullable slots, object classes and lengths before committing state.
- `dispatch(ms)` returns one owned `Frame` with `source`, `opcode` and `args`, including core traffic. `.New(object)` is an incoming constructor. The server application must process `get_registry`, send `global` and `global_remove` on each registry, and reply to `sync` with `wl_callback.done` after prior requests. Client and server track these announcements. `globals(registry)` returns a snapshot. `bind(registry,id,name,ceiling)` selects the lowest of the advertised version, local XML version and nonzero ceiling. A typed child inherits its parent's version capped by its own XML.
- Use `alive(object)` before acting on saved objects. Handles carry connection and generation information. `interface_name(object)` can inspect a snapshot after destruction. A local destructor immediately disables sends. Events in flight before the matching `delete_id` can still carry this stale handle. An incoming terminal event ends dispatch on that object. The server automatically queues `delete_id` for retired client IDs. Client allocation waits for that acknowledgement. Server-created IDs recycle without it.
- `.Int` and signed 24.8 `.Fixed` use raw i32 values. `.Uint` preserves enum and flag bits. `.Text` requires UTF-8 and no interior NUL. Empty strings have a one-byte terminator and differ from null. Nullable empty and null arrays share the zero-length representation and decode as `.Array([])`. The encoder emits zero padding. The decoder ignores padding contents and rejects unaligned frames, invalid lengths and trailing words.

## Polling, errors and ownership

A connection has one reader. `dispatch(ms)` flushes and polls against a monotonic deadline. It returns `.None` on timeout and keeps incomplete input. Zero never sleeps. An external reactor can drain `dispatch_pending()` before sleeping, call `flush()`, watch `poll_fd()` for input plus writable readiness while `wants_write()`, then call `dispatch(0)` on readiness. Never read, write or close the borrowed poll descriptor directly.

A full output queue rejects the operation with `.WouldBlock` before consuming a constructor ID or destroying a handle. Keep the arguments and retry after making progress. `dispatch_pending()` can also report `.WouldBlock` when an automatic acknowledgement needs space. `pending_bytes()` counts unsent bytes. A false `flush()` means bytes remain after a blocked or interrupted write. Always flush final messages before closing. Use a sync barrier if peer processing matters.

The connection owns every received or adopted descriptor. `adopt_fd(move fd)` consumes ownership even on error. Send `.Fd(handle)` to queue a close-on-exec duplicate. The caller may then `close_fd(handle)` or transfer ownership out with `take_fd(handle)`. The runtime sends each duplicate exactly once, even after a short write. Bytes and SCM_RIGHTS are independent ordered streams. A complete frame waiting for descriptors stays queued. Closing releases outstanding slots and unsent or unmatched rights.

Invalid peer input, truncated control data, exhausted inbound limits and transport failures invalidate the connection. EOF with a partial frame or unmatched rights is a protocol error. Clean EOF reports `.Disconnected`. A valid `wl_display.error` is delivered once with its object, code and text, then dispatch stops. A server may queue and flush this error explicitly. Malformed input does not generate an automatic error reply. Always close the linear connection.

## Limits and evidence

- Maximum 4,096 bytes per frame including header, terminators and alignment, 20 expanded arguments, one constructor per message. Dynamic constructors are supported only for registry binding.
- Each direction buffers at most 131,072 payload bytes. At most 28 outgoing rights can be queued together. Each receive has room for 28 rights. At most 64 unmatched incoming rights and 64 live descriptor slots per connection.
- Up to 4,096 client IDs starting at 2, plus the display, and 4,096 server IDs starting at 0xff000000. Allocation grows each namespace sequentially or reuses a hole. Up to 1,024 active announcements across registries per connection, with interface names of 1–255 bytes.
- The transport enforces XML-level message checks. The application owns policy, object roles, configure sequences, SHM layout validation, authorization, rate limits, and multi-client scheduling. Strict lifetime handling assumes XML destructors. Implicit destruction outside that model and late binds racing global removal can terminate a connection. No desktop compatibility or security audit is claimed.

Tested with Blood 0.0.23, libwayland and wayland-scanner 1.26.0 and wayland-protocols 1.50. Private tests cover the native pair, a native client against [C echo](../tests/echo-server.c), a native server against [C clients](../tests/echo-client.c), and a native client against the [C xdg-shell peer](../tests/window-server.c). The last checked 320×180 and 641×361 XRGB8888 pixels, ping, resize, frame callbacks, delayed buffer release and close. [Wire failures](../tests/native/failure_tests.blood) and [descriptor tests](../tests/native/rights_tests.blood) exercise fragmentation, malformed messages, queue bounds, early reuse, truncation and descriptor counts. The native pair forces short writes with 28 queued descriptors. Linkage is checked on the built native test binary.

### Cross-backend gates

The main verifier also runs the native client against the SDK headless
server and the libwayland-backed typed benchmark client against the native
server (9,216 checked echoes). With `--headless` and `--weston` the native
client discovers the real registry, maps SHM, receives a frame callback,
detaches and waits for release on each isolated compositor. These checks
cover a single window and core sync, without making the experimental
transport interchangeable with the default API.

## High-throughput dispatch

Use `send_args` for a borrowed array of checked values. The encoder writes
directly into the transmit queue and rolls back the cursor on argument,
capacity or descriptor errors. The original `send` and `dispatch` remain
available. `dispatch_into(timeout_ms,mut values)` returns the source and
opcode and reuses the caller's vector. `pending_into(mut values)` performs
the same decode without polling. Always process received FDs before reusing
the vector. Descriptor ownership stays with the connection until transferred.

For a known high-rate message, `send_packed` and `take_packed` use numeric
words in wire order and at most one final byte span. The generated schema
must allow this shape. Signed and fixed-point arguments use their original
32-bit patterns. Strings exclude the trailing NUL and must be valid UTF-8.
The decoder checks the object generation, opcode, version, size, padding
bounds, text terminator and content. It copies into reusable caller storage.
Object references, constructors, destructors, nullable fields, FD transfer
and display/registry lifecycle messages stay on the general path.

Drain a known message with `take_packed` until WouldBlock. On a different
opcode or incomplete frame it leaves the input untouched. Call
`pending_into` to handle other messages in order. Only if that returns
None should a reactor use `refill(ms)`, which flushes and waits for one
additional input block. True means new bytes arrived. They may form a
partial frame. False means timeout. Keep the ordinary error and
backpressure rules for both paths.

The [native echo adapter](../tests/native-bench/main.blood) exercises this
pattern against three independent peers. The [regression fixture](../tests/native/packed_tests.blood)
checks invalid UTF-8, a failed typed send, Unicode batches, teardown,
fallback and stale handles. See [measurements](PERFORMANCE.md).

## Cancelled frame callbacks

A server that has processed a surface destructor can retire an outstanding
frame callback with `cancel_frame(callback)?`. Flush the resulting delete_id
before the peer recycles the ID. The client accepts this implicit retirement
only for a frame belonging to the destroyed surface generation. A sync
callback still requires done. The independent window test covers both
normal completion and cancellation with the last buffer still held.

## Drive reads and writes separately

Watch the borrowed `poll_fd()` with the application's reactor. On
readability, `read_ready(4096)?` takes at most 4 KiB into the receive
queue. It never flushes a queued request. On writability,
`write_ready(1024)?` sends at most 1 KiB and never reads. Both methods
work on the client and server. Each performs at most one nonblocking
socket operation, capped at 16 KiB even for a larger budget. A zero
budget is a no-op. A zero result also covers interruption, backpressure
or an empty transmit queue. End of stream is an error.

```blood
if readable { let _ = conn.read_ready(4096)? }
if writable { let _ = conn.write_ready(1024)? }
```

Check `buffered_bytes()` and `buffered_fds()` for unread input and
`pending_bytes()` and `pending_fds()` for unsent output. A byte count
can represent a partial message. The first successful write transfers
the queued descriptors. Their count can fall to zero while unsent bytes
remain. A received descriptor stays buffered until its complete message
is decoded. Use `dispatch_pending()` or `pending_into` to drain frames
before sleeping. If decoding needs space to acknowledge a destructor,
drain output and retry. Watch writable readiness only while
`wants_write()`. With edge-triggered polling reschedule work yourself
after hitting a budget, or keep draining until no progress is possible.

The [reactor test](../tests/native/reactor_tests.blood) checks a byte at
a time, every split of a 24-byte message, text ownership across reads and
an FD sent with the first byte. `tests/native.sh --release` runs it
without an active desktop.

## Experimental native window

Use `SDK_NATIVE_WINDOW=only scripts/sdk.sh --client-only ./app scale_client`
to build just the native window packages and the sample client. Build it
inside `app` with `blood build scale_client.main --release -o ./client`.
This variant omits wlgen, wlinput and the default App. Both native
executables in the standalone example and integration tests are checked
with ldd. Header installation and XML discovery are separate from runtime
linkage.

To expose both window APIs together set `SDK_NATIVE_WINDOW=1` when
calling `scripts/sdk.sh`. This adds the
existing wlnative package to wlwindow and includes the
[NativeWindow implementation](../window/native/window.blood).
Give the application direct dependencies on wlwindow and wlnative with
`allow_ffi: true`. Use `provide { wlnative.Native }`. The default App
and its connection remain unchanged.

```blood
let win = wlwindow.NativeWindow.open(path,"Demo",wlwindow.Size { width: 640, height: 360 })?
defer win.close()
while !win.closed() {
    win.poll(1000)?
    if !win.ready() { continue }
    let size = win.size()
    let pixels = Vec.zeroed_u8((size.width*size.height*4).to_u64())
    let _ = win.present(pixels)?
}
```

Use an absolute Unix socket path, or pass a fresh client connection to
`from_connection`. Poll processes one event at a time. The window handles
ping, configure, acknowledgement, frame callbacks, up to three pending
buffer releases and XDG close. A server-requested close or a call to
`request_close()` detaches the surface. Keep polling until `closed()`
to drain releases. A caller can always tear down with `close`.
The client retains up to three XRGB8888 buffers. It reuses a matching
memfd only after release. A new size retires unused storage and leaves
busy buffers alone. The lower-level `update_snapshot` accepts only a
same-length image and a live descriptor created by `snapshot`. The caller
is responsible for waiting for release before writing.

When the server offers both viewporter and fractional-scale-v1, use
`logical_size()` for layout, `scale_120()` for the preferred scale in
120ths and `size()` for the pixel dimensions required by `present`.
Dimensions round to the nearest pixel, ties upward. The limit is 8192
per side. The default scale is 120. Run
[`./examples/headless-scale.sh`](../examples/headless-scale.sh) to test
a scale transition and a resize without a current display or GPU.
This single-toplevel experiment has no input, popups or clipboard support. The [independent C peer](../tests/native.sh) checks
two frame sizes and a delayed release. The same test executable uses
`NativeWindow.open` and client-initiated shutdown on a private Cage output
with `NATIVE_CAGE=1 tests/native.sh --dev`.

The transport now sends from the byte queue directly when it has no
outgoing descriptors. `refill_blocking()` is reserved for a trusted
blocking socket under an external timeout. It may wait indefinitely.
Use `refill(ms)` for general applications. Descriptor handling, schema
checks and ownership rules apply in both paths.
