# Integrating a client with poll

The [working example](../examples/poll/step.blood) watches the display and a second application descriptor in one poll call. [The integration test](../tests/multi/loop.blood) supplies a private server's event fd as the second descriptor. Run `tests/verify.sh` to build and exercise it. The example declares `poll` in its own FFI manifest. An application with an existing reactor can use its own readiness API.

## One reader per connection

1. Register the borrowed `poll_fd()` for input. Leave all socket reads, writes and closing to the connection.
2. Call `prepare_read()`. If it returns false, call `dispatch_pending()`, process its batch and retry before sleeping. An empty batch can still mean the registry changed.
3. After a successful prepare, call `flush()`. If it returns false, the socket is full. Add write interest while keeping read interest. Reattempt the flush when writable and remove write interest once it succeeds.
4. On input, hangup or socket error, call `read_events()` once. On any other wakeup, including timeout, interruption, an application event or write readiness alone, call `cancel_read()` once. Do this before processing unrelated work. A fatal flush error or closing the connection cancels automatically.
5. Dispatch pending events after reading. Recompute the remaining time from an absolute monotonic deadline on each iteration. If both descriptors were ready, service both. Flush new requests before blocking again.

Preparing twice, dispatching during a prepared read, or reading or cancelling without preparation returns `.Argument`. A failed transport or malformed event invalidates the connection. Inspect `protocol_error()` before closing. A protocol error exposes the numeric code, object ID and interface when available. The interface can be empty if libwayland cannot resolve the object. Record `object_id(proxy)` while the proxy is live if you need to correlate a failure. Object IDs can be recycled.

For a dedicated connection without a reactor, `dispatch(ms)` uses the same read and write readiness path. It returns an empty batch on idle timeout. `roundtrip(ms)` waits for a sync callback on the default queue. A barrier timeout invalidates the connection.

## Multiple queues

Create a bounded set of queues with `create_queue()`. Assign a proxy with `set_queue(proxy,.Some(q))` or restore the default with `set_queue(proxy,.None)`. Children inherit their parent's native queue at creation. Already queued events stay on their original queue. Drain it before a handoff if order matters.

One read can fill every queue. Dispatch each with `dispatch_queue_pending(q)` and service the default queue with `dispatch_pending()` for registry changes. Before sleeping, drain all queues your loop owns. `prepare_read_queue(q)` checks only the selected queue. A successful preparation reserves the same display-wide reader.

Use `dispatch_queue(q,ms)` to wait for one read or drain already queued events. A read that fills only another queue can return an empty batch. `roundtrip_queue(q,ms)` puts the sync callback on the selected queue and dispatches it through that barrier. Registry changes stay pending on the default queue. A barrier timeout invalidates the connection. [Queue handoff tests](../tests/multi/loop.blood) · [C peer barrier test](../tests/consumer/main.blood)

Keep interdependent proxies together, especially when an event references a server-created object whose constructor has yet to run. Separate queues have no global callback order. Use one thread per connection. Queue handles are specific to that connection and live until close. Reuse them across frames.

## Presenting SHM frames

Bind `wl_shm`, choose an advertised format and finish the xdg-shell configure handshake first. A single upload uses `conn.create_shm_buffer(shm,width,height,stride,format,pixels)?`. Attach and commit the returned proxy, then destroy it after release. [Window example](../examples/window/main.blood)

For repeated frames, use a v4 or newer `wl_surface`. The swapchain shares one memfd across two images by default. Pass `3` as the final argument for triple buffering. Each upload takes exactly `stride * height` bytes including any row padding.

```blood
let chain = conn.create_shm_swapchain(shm,width,height,width*4,.Entry_xrgb8888)?
defer { let _ = try conn.destroy_shm_swapchain(chain) }
let submitted = conn.present_shm(chain,surface,pixels)?
```

A successful call queues attach, full buffer damage and commit. Flush or dispatch to send the requests. If every buffer is busy, the call returns false before writing pixels or queuing requests. Retry after dispatching `wl_buffer.release` on the queue inherited from `wl_shm`. A frame callback controls pacing. Only a buffer release permits reuse.

For partial updates call `present_shm_damaged` with the complete image
and a nonempty rectangle covering every changed pixel since the last
successful submission. Each slot receives a full image on first use.
While it is busy the connection accumulates a bounding rectangle of
missed changes. Reusing the slot copies that region, accounting for
pixel format and stride. Keep pending damage after a false result.

Alternating swapchains on one surface or attaching a buffer manually
invalidates the old damage history. The next upload restores a complete
image for each newly selected slot. Supply the complete current image
even for a small damage rectangle.

Leave buffer attachments and destruction to the swapchain. Create a new chain on resize and retire the old one with `destroy_shm_swapchain`. The connection also reclaims outstanding buffers and files at close. [Out-of-order release test](../tests/multi/shm.blood)

## 0.1.4 borrowed FDs and reusable batches

`c.wait(timeout_ms,watches)?` takes up to 15 `wlgen.Watch { fd, mask }`
values and returns events plus ready descriptors. The default mask is
POLLIN. The returned mask is the poll result including error and hangup
bits. Never register the display itself. A pending queue makes the wait
nonblocking. Prepared reads are resolved before returning.

`wlgen.Batch.new()` and `c.dispatch_into(ms,mut batch)?` retain vectors.
Borrow `batch.events()` until the next mutable use. The server has the
same pattern. Descriptor handles remain owned by the connection or
server. Recycling event storage never closes them on the caller's behalf.
The caller must close or transfer each received descriptor. For
variable-length strings, arrays and queue overflow storage allow for
allocations. [Measurement and caveats](PERFORMANCE.md).

`set_event_limit(n)` bounds the client callback batch (default 65,536).
An overrun fails the connection. `registry_revision()` changes on global
addition/removal. Check `advertised(id)` to detect loss of a bound global.
