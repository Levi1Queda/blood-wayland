# DMA-BUF format tables

`linux-dmabuf-v1` carries the format table of a `zwp_linux_dmabuf_feedback_v1` object in a file descriptor, not in the protocol stream. Both packages include helpers for that table. These table helpers handle wire metadata. The optional GPU packages below cover image import and rendering.

A table is an array of 16-byte entries: a `u32` fourcc, 4 bytes of padding and a 64-bit DRM modifier. Modifiers are kept whole, including implicit and vendor-specific bits.

## Server side

`Server.dmabuf_table` encodes a slice of `DmabufFormat` into a fresh file sealed against writes, growth and truncation. It returns `(Descriptor, u32)` with the descriptor and byte size. Pass them to `zwp_linux_dmabuf_feedback_v1_event_format_table_send`, then close your copy of the descriptor.

`dmabuf_indices` encodes the `u16` indices for a `tranche_formats` event and rejects out-of-range indices.

```blood
let (fd, size) = host.dmabuf_table(formats)?
wlserver.zwp_linux_dmabuf_feedback_v1_event_format_table_send(
    mut host, feedback, fd, size
)?
host.close_fd(fd)?
let indices = wlserver.dmabuf_indices(formats, [0])?
wlserver.zwp_linux_dmabuf_feedback_v1_event_tranche_formats_send(
    mut host, feedback, move indices
)?
```

## Client side

After `zwp_linux_dmabuf_feedback_v1_decode_event` returns `.FormatTable`, call `Connection.read_dmabuf_table` with the received descriptor and advertised size. The read copies the table without mapping peer memory. The caller keeps ownership of the descriptor and may close it right after the read. A size that is not a multiple of 16 fails with `.Protocol`, a short read with `.Transport` and a table over the index bound with `.Unsupported`.

`dmabuf_tranche` resolves a `tranche_formats` index list against the table, preserving wire order. Odd payloads or indices outside the table fail with `.Protocol`. Group events per tranche and publish the new preference at `tranche_done`.

```blood
let .Some(.FormatTable { arg_fd, arg_size }) =
    wlgen.zwp_linux_dmabuf_feedback_v1_decode_event(conn, event)?
else { fail .Protocol }
let table = conn.read_dmabuf_table(arg_fd, arg_size)?
conn.close_fd(arg_fd)?
```

`DmabufFormat.from_parts(fourcc, hi, lo)` builds a modifier from the driver's two words and `parts` splits it back. The multi-client test drives a full v4 feedback exchange over a private socket and checks these bounds and errors.

## 0.1.4 optional GPU path

The [EGL guide](EGL.md#explicit-sync-over-a-private-wayland-connection)
documents format negotiation, single-plane import and export, explicit
sync_file fences and the opt-in GPU verification. The default bindings
and the software compositor have no EGL link requirement.
