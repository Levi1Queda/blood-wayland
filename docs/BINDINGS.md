# Generated typed bindings

The `--client` and `--server` scanner modes keep the low-level ABI helpers and add typed helpers for messages sent and received by that side. The standalone mode stays low level. Generated code remains ordinary Blood and uses the existing `wlgen` client or `wlserver` server runtime.

## Binding a global

After `conn.roundtrip(1500)?`, use `wlgen.wl_compositor_bind(mut conn,4,6)?` to require version 4 and accept up to version 6. The scanner emits `<interface>_bind` for each client interface except the display and registry. It searches the current registry cache and caps the version at the generated schema and caller ceiling. Ties use announcement order. The call fails with `.MissingGlobal` for an absent interface and `.Version` for an invalid range or insufficient version.

Use `conn.bind(id, interface, ceiling)` to select a particular output or seat by registry ID. [Version selection tests](../tests/multi/registry.blood)

## Message helpers

For an outgoing request, client output provides a function named `<interface>_request_<name>_send` or `<interface>_request_<name>_construct`. The construct form is used when the request creates a statically named `new_id`. For an outgoing server event, the names are `<interface>_event_<name>_send` and `<interface>_event_<name>_spawn` when the event creates a child object.

The generated function takes the runtime, the target proxy or resource, and one typed parameter per argument (excluding the constructor's `new_id`). It checks the target interface before using the generated opcode. Strings, arrays, descriptors, and nullable values are passed with their declared Blood types. Object arguments use `Proxy` on the client and `Resource` on the server.

For example, an echo request with a `uint` serial and a string payload produces `demo_echo_v1_request_echo_send`:

```blood
wlgen.demo_echo_v1_request_echo_send(
    mut conn,
    echo,
    1,
    "hello"
)?
```

For a request that creates a named child interface, the client wrapper returns its proxy:

```blood
let child = wlgen.wl_compositor_request_create_surface_construct(mut conn, compositor)?
```

Server event wrappers return a resource for an event that creates a child. Ordinary send wrappers return `()`.

## Incoming messages

Each receiving side also gets a typed enum and decoder: `<interface>_Event` with `<interface>_decode_event` on the client, and `<interface>_Request` with `<interface>_decode_request` on the server. Variants are named after the message in PascalCase and carry fields named `arg_<name>` with the declared Blood types. Enum arguments use the generated enum type.

The decoder returns `.None` when the message belongs to a different interface, such as a connection event or another proxy. It fails with `.Version` when the negotiated version is too low, `.Protocol` for an unknown opcode, wrong argument count or type, a referenced object of the wrong interface, or an unknown descriptor slot, and `.Closed` while the runtime snapshot is no longer valid.

The checks use the interface recorded in the handle. A final event that arrived in the same batch as a destructor stays decodable after the proxy or resource has been released, but decoding never revives the object or authorizes a send.

```blood
let .Some(.Reply { arg_serial, arg_text }) =
    wlgen.demo_echo_v1_decode_event(conn, replies[0])?
else { fail .Protocol }
```

Text and array fields are copies owned by the caller. Object fields are checked handles and descriptor fields refer to slots already owned by the runtime. Release received descriptors with `close_fd` when they are no longer needed.

## Enum arguments

In typed output, each XML enum becomes an enum named `<interface>_enum_<name>_Type`. Its variants are `Entry_<entry-name>` plus `Unknown(u32)`. The `Unknown` case preserves values introduced by a newer protocol version. Bitfields use the same representation, so callers can also pass an unknown combination unchanged.

```blood
let format = wlgen.wl_shm_enum_format_Type.Entry_xrgb8888
```

Enum values are converted to and from their wire representation by generated helpers. A local reference such as `enum="format"` resolves within the argument's interface. A qualified reference such as `enum="wl_shm.format"` resolves to that interface, including when it is declared in another XML file. `--catalog` rejects unresolved or malformed enum references across the complete input set.

## Low-level API

The existing `<interface>_<direction>_<name>_args` builders and `<interface>_<direction>_<name>_decode` functions remain available. They expose ABI words and are useful for generic dispatch, testing, and custom codecs. Applications using these functions must still choose the correct target, maintain object lifetimes, respect nullability and negotiated versions, and interpret enum integers themselves.

High-level helpers are generated for statically typed messages representable by the runtime. The typed scanner counts the expanded wire slots for dynamic constructors and rejects messages over libwayland's 20-slot limit. The raw scanner can still inspect these declarations. Both bind APIs handle the dynamic `wl_registry.bind` request.

## Message tracing

Enable a bounded history with `conn.set_trace_limit(128)` or `host.set_trace_limit(128)`. Calling `take_trace()` drains it in order. The `dropped` count reports how many earlier records were overwritten since the previous drain. Setting a new limit clears the history. Zero disables tracing and is the default.

Each entry identifies the direction (`.Request` or `.Event`), interface, message, opcode, object ID, version, wire byte count including headers and padding, and descriptor count. The server includes the client ID. The client reports zero for that field. Text, arrays and descriptor numbers stay out of the trace.

The trace covers application messages accepted for marshalling and delivered by dispatch. Internal display and registry traffic, connection lifecycle events and rejected sends are outside the trace. Outgoing entries record submission before transport delivery. [Roundtrip, overflow and descriptor tests](../tests/multi/trace.blood)

## Scanner modes

Use [generated typed calls](#message-helpers) for outgoing messages and [typed decoders](#incoming-messages) for incoming ones. The window example uses typed constructors, nullable objects, enum arguments and destructors. The multi-client test exercises both decoders on malformed messages and expired handles.

```sh
(cd scan && env -u BLOOD_DB blood build scan.main --release -o ../wl-scan)
./wl-scan tests/echo.xml > /tmp/echo-raw.blood
./wl-scan --client tests/echo.xml > /tmp/echo-client.blood
./wl-scan --server tests/echo.xml > /tmp/echo-server.blood
```

Each command above reads one file and writes Blood source to stdout. Redirect to a temporary file and check the exit status before replacing generated code. Diagnostics for malformed declarations include a byte offset.

- Default output is standalone low-level code for a package called `wlgen`. It includes request builders, event decoders, interface versions, opcodes, signatures, interface references, enum values and destructor flags.
- `--client` also emits interface descriptors for the client template. The registry demo uses these descriptors to construct native tables for a private protocol without exported library symbols.
- `--catalog` takes one or more XML files and emits the interface index used by both packages. The assembler invokes it automatically.
- `--server` generates request decoders and event builders plus descriptors. The assembler combines them with [the shared ABI definitions](../shared/abi.blood) and [server runtime](../server/), changing the standalone namespace to `wlserver`.

Choose one mode per interface. Compile legacy protocols separately if they reuse stable names. Low-level argument slots represent the in-memory libwayland ABI. Addresses are borrowed u64 values. Fixed-point values use the signed 24.8 representation. A caller using the raw API is responsible for object lifetimes, nullability, negotiated versions and file descriptors.

Use trusted protocol XML. The reader handles the Wayland vocabulary, quoted attributes, comments, an optional XML declaration and CDATA in descriptions and copyright notices. Generated comments preserve notice text, including numeric references and the five predefined XML entities. The scanner does not implement DTDs, external entities, or general entity expansion. Interface and enum references are checked during package assembly.

## 0.1.4 additions

Metadata tracing now includes a monotonic `time_ns` for each record.
This records marshalling or dispatch time in the current process. Use
presentation feedback for compositor timing. The [CLI probe](DEVTOOLS.md)
does not inspect another process. The [scanner guide](SCANNER.md) covers
XML documentation, bitfield operations, projection, validation and XML
compatibility checks. The ABI-word helpers remain available.

Use the [protocol matrix](PROTOCOLS.md) to distinguish generated calls,
client extensions and globals actually implemented by the compositor.
