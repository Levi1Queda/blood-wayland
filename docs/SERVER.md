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

For SHM, see [the checked layout and row reader](../server/shm.blood). The SDK uses copied pixels from application-managed pools. It does not install a second built-in wl_shm global or expose mapped pointers.
