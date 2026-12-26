# blood-wayland

[![CI](https://github.com/Levi1Queda/blood-wayland/actions/workflows/ci.yml/badge.svg)](https://github.com/Levi1Queda/blood-wayland/actions/workflows/ci.yml)

Build Wayland clients and servers in [Blood](https://blood-lang.org/) from standard or custom protocol XML. The scanner generates typed calls for client requests and server events, and typed decoders for incoming requests and events. The runtime checks object lifetimes and negotiated versions, and delivers messages as owned batches.

Use **`wlgen`** for clients, **`wlserver`** for servers, or both in one process. Each package links directly to its system libwayland library and ships without C sources. The scanner uses only the Blood standard library.

**Developer preview** · Linux x86-64 · Blood 0.0.23 · [MIT](LICENSE)

## Quick start

You need Blood, Bash, `pkg-config`, the Wayland client and server development files, and `wayland-protocols`. The examples have been tested with libwayland 1.26.0 and wayland-protocols 1.50.

```sh
git clone https://github.com/Levi1Queda/blood-wayland.git
cd blood-wayland
(cd scan && blood build scan.main --release -o ../wl-scan)
./examples/window.sh --blood
```

The [window client](examples/window/main.blood) connects to a [small Blood server](examples/headless-server/main.blood) over a private socket. The server checks a 640 × 360 frame in shared memory, releases the buffer and closes the window. This runs without a desktop or GPU.

To see the window in your Wayland session, run `./examples/window.sh`. To list advertised interfaces and versions, run `./examples/inspect.sh`.

<img src="docs/sunset.png" alt="Procedural sunset drawn by the Blood Wayland window example" width="640">

## Generate bindings

Pass the same XML to each side of your protocol. The assembler includes the system core protocol automatically and writes each package to a new directory.

```sh
./assemble.sh ./wlgen tests/echo.xml
./assemble.sh --server ./wlserver tests/echo.xml
```

For example, the [echo protocol](tests/echo.xml) defines a request with a serial number and a string. Once the client has discovered the global, it can bind and send a request without constructing wire arguments by hand.

```blood
let echo = conn.bind(global.id, wlgen.demo_echo_v1_interface(), 2)?
wlgen.demo_echo_v1_request_echo_send(mut conn, echo, 1, "hello")?
let replies = conn.dispatch(1500)?
```

The timeout is in milliseconds. An idle timeout returns an empty batch. The [complete client and server](docs/ECHO.md) show how to check the reply and release resources.

## Developer guides

- [Package integration](docs/DISTRIBUTION.md) — generate standalone Git dependencies and pin their revisions.
- [Bindings](docs/BINDINGS.md) — typed calls and decoders, enums, constructors and low-level ABI helpers.
- [Cookbook](docs/COOKBOOK.md) — short programs for the common recipes.
- [Client event loops](docs/LOOP.md) — polling, backpressure, cancellation and native queues.
- [Server integration](docs/SERVER.md) — credentials, private globals, event sources and shared memory.
- [DMA-BUF format tables](docs/DMABUF.md) — announce and read linux-dmabuf feedback formats.
- [Versioning](docs/VERSIONING.md) — 0.x policy, pinning and compatibility.
- [Compatibility and testing](docs/TESTING.md) — supported configurations, interoperability and benchmarks.
- [Changelog](CHANGELOG.md) — release history.

## License

[MIT](LICENSE). Generated bindings retain the original protocol notices.
