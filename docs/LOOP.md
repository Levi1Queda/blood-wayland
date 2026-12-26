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

One read can fill every queue. Dispatch each with `dispatch_queue_pending(q)` and service the default queue with `dispatch_pending()` for registry changes and sync callbacks. Before sleeping, drain all queues your loop owns. `prepare_read_queue(q)` checks only the selected queue. A successful preparation reserves the same display-wide reader. The convenience waits only dispatch the default queue.

Keep interdependent proxies together, especially when an event references a server-created object whose constructor has yet to run. Separate queues have no global callback order. Use one thread per connection. Queue handles are specific to that connection and live until close. Reuse them across frames.
