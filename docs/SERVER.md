# Server integration

[The integration test](../tests/multi/extensions.blood) exercises these APIs on private sockets. Use the [Git manifest](DISTRIBUTION.md) for the full callback grant list. The new `.Ready` case must be handled by consumers with exhaustive event matches.

## Client identity and visibility

`credentials(client)` returns the kernel peer PID, UID and GID for a live client. Socket pairs and passed sockets can identify the process that created the socket. Avoid treating a PID as persistent identity.

`publish_for(client, interface, version)` restricts both registry advertisement and binding to that exact client generation. Ordinary `publish` is public. The filter runs synchronously inside libwayland, including during publication. It reads a stable client token installed before the global is announced. Remove private globals after disconnect. Withdrawn global metadata lives until server shutdown. This is a fixed visibility rule per global. Arbitrary application callbacks and dynamic changes to an existing global's audience are outside this API.

`post_error(resource, code, message)` sends a fatal protocol error to the resource owner. Use a protocol-defined code, avoid embedded NULs and stop processing requests from that client. The SDK passes the message as data to a fixed format string. Flush and continue servicing the display. Other clients remain independent.

## Event sources

Use the returned `Source` handle to match `.Ready { source, mask }` in ordinary dispatch batches. Remove it with `remove_source(source)`. Removed handles cannot control a later registration. A batch already returned to the caller can contain an older notification. The server removes outstanding registrations on close.

- `add_timer()` creates a disarmed one-shot timer. Use `update_timer(source, milliseconds)` to arm or rearm and zero to disarm. The event mask is zero.
- `add_fd(fd, mask)` watches a borrowed descriptor. Keep it open until removal. Combine `READABLE` and `WRITABLE` with bitwise OR. `update_fd(source, mask)` changes interest. Handle `HANGUP` and `IO_ERROR` even if only input was requested. The application owns I/O.
- `add_signal(number)` uses libwayland's Linux signal source. Its event mask is zero. Manage signal masks on the event loop thread and block the signal on other threads before using process-directed signals. Registration can block the signal on the calling thread. Removal does not restore the previous mask. The integration test raises SIGUSR1 on its own thread in a disposable process.

## Shared memory

Publish `wl_shm` and send the supported formats on bind. To delegate pool ownership to the SDK, call `host.track_shm(event)?` exactly once for **every** event in dispatch order, including `.Released` after disconnect. Process each event immediately after that call. A buffer used in one request can be destroyed later in the same batch. [Headless server](../examples/headless-server/main.blood)

The tracker takes ownership of each `create_pool` descriptor and invalidates the original handle. It accepts growing pools and keeps a retired pool's file until the last buffer is gone. A layout from `host.shm_layout(resource)?` expires when you process that buffer's `.Released` notification. Sending `wl_buffer.release` simply tells the client that it can reuse the storage. Finish copying before sending that event.

For application-managed pools, retain the descriptor, construct layouts with `host.shm_buffer` and close the descriptor after the last dependent buffer. Choose one ownership model per pool.

Both paths support XRGB8888, ARGB8888, XBGR8888, ABGR8888 and RGB565. `read_pixels` reads whole pixels in a single row. `read_rect(layout,x,y,width,height,mut bytes)` copies the original little-endian bytes, skipping stride padding. Allocate exactly `width * height * layout.bytes_per_pixel()` bytes using widened arithmetic. Check dimensions against your memory budget before allocating. A short file read fails with `.Transport`. Discard the output on failure. [Layout and lifetime tests](../tests/multi/shm.blood)

## Optional compositor and quotas

[wlcompositor](COMPOSITOR.md) handles protocol state and SHM tracking
above Server. Do not feed the same event to both trackers.
`set_request_limit(n)` sets a per-client budget for binds and SDK requests
per event-loop dispatch, default 65,536. A violating peer is rejected.
Core libwayland requests and destruction callbacks are outside this count.
Use the compositor image, surface, client and resource limits as well.
Use `wlserver.Batch.new()` with `dispatch_into` for reusable event storage.
The same alive and descriptor rules apply.

## Optional sealed pool reads

For a trusted client using fixed-size memfd buffers, call
`host.map_sealed_pool(buffer)?` after tracking the buffer. A true result
selects a read-only shared mapping for that pool. The server checks
F_SEAL_SHRINK and F_SEAL_GROW, probes the declared end and limits all
mappings to 256 MiB per display. A false result leaves pread active.
The pool cannot be resized after mapping. Release events and server
shutdown unmap the storage. Existing `read_rect` and `read_pixels` still
copy into owned memory. File seals constrain size only. Pixels can change
during a read and there is no SIGBUS recovery. Use the default pread
path for untrusted clients.
