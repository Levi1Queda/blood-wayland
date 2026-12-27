# <img src="brand/logo.png" alt="blood-wayland" width="620">

[![CI](https://github.com/Levi1Queda/blood-wayland/actions/workflows/ci.yml/badge.svg)](https://github.com/Levi1Queda/blood-wayland/actions/workflows/ci.yml)

**blood-wayland** is a Wayland library and XML protocol scanner written in [Anomaly’s Blood programming language](https://github.com/anomalyco/blood). Build native Linux windows, implement Wayland servers and test both in headless CI. The scanner generates typed requests, events and decoders from standard or custom XML. The runtime checks object lifetimes and negotiated versions and delivers messages as owned batches.

Use **`wlgen`** for clients, **`wlserver`** for servers, or both in one process. Each package links directly to its system libwayland library and ships without C sources. The scanner uses only the Blood standard library.

**0.1.3 developer preview** · Linux x86-64 · Tested with Blood 0.0.23 and 0.0.25 · [MIT](LICENSE)

Version 0.1.3 adds version-aware binding, reusable SHM buffers and per-connection message tracing. Regenerate both packages together to use the new APIs. [Benchmarks](docs/perf/2026-12-27.md) · [Changelog](CHANGELOG.md#013---2026-12-27)

[Headless window tutorial](https://levi1queda.github.io/blood-wayland/headless-window/) · [XML code generator](https://levi1queda.github.io/blood-wayland/xml-bindings/) · [Wayland server tutorial](https://levi1queda.github.io/blood-wayland/wayland-server/)

## Quick start

Blood 0.0.25 works with blood-wayland 0.1.3. The scanner and CI pin Blood 0.0.23. To use 0.0.25, confirm it with `blood --version` and run `export BLOOD_TOOLCHAIN=local` in your shell before running the commands below. This tells Blood to use the compiler on `PATH`. [Blood installation and platform requirements](https://github.com/anomalyco/blood/blob/v0.0.25/README.md#get-started)

On Linux x86-64, you also need Clang 16+, Git, Bash, `pkg-config`, the Wayland client and server development files, and `wayland-protocols`. Both Blood versions passed the window test on Weston 15.0.2 headless with Pixman, using libwayland 1.26.0 and wayland-protocols 1.50.

Run from the repository root. This builds the scanner and runs a private xdg-shell client and server.

```sh
./examples/window.sh --blood
```

Expect `frame 640x360 XRGB8888` and `buffers released, window closed`. The server checks pixels in shared memory before releasing the buffer. This runs without a desktop or GPU. [Client source](examples/window/main.blood) · [Server source](examples/headless-server/main.blood) · [Mar Morto resize demo](docs/COOKBOOK.md#consume-the-sdk-from-a-compositor)

To see the window in your Wayland session, run `./examples/window.sh`. To list advertised interfaces and versions, run `./examples/inspect.sh`.

<img src="docs/sunset.png" alt="Procedural sunset drawn by the Blood Wayland window example" width="640">

## Build the Wayland scanner

On `main`, [workspace.blood](workspace.blood) builds the standalone `wl-scan` program. Its [package manifest](scan/package.blood) selects [scan.main](scan/main.blood). The [parser](scan/xml.blood) reads protocol XML and the [emitter](scan/emit.blood) writes Blood source. From the repository root, run these commands with Blood 0.0.23 and Clang 16+.

```sh
blood check
blood test
blood build scan.main --release -o ./wl-scan
./wl-scan --client tests/echo.xml
```

The last command prints client bindings including `demo_echo_v1_request_echo_send`. Use `--server` to inspect the other side. On the v0.1.3 tag, run the first three commands inside `scan/` and use `../tests/echo.xml` as input.

The workspace includes only the scanner. The [client](client/) and [server](server/) templates become buildable packages after assembly with [shared code](shared/) and the selected protocol XML. See the [window client](examples/window/main.blood) and [headless server](examples/headless-server/main.blood) for working consumers. Run `tests/verify.sh` to test them together.

## Start a project

Generate an editable app with two pinned Git dependencies. Replace `tests/echo.xml` with your protocol or omit it for core Wayland. Choose a new directory.

```sh
./scripts/export-local-git.sh --example ./my-wayland tests/echo.xml
./my-wayland/app/run.sh
```

The starter creates and destroys a surface on a private display. Edit `app/main.blood` to use your bindings. [Integration guide](docs/DISTRIBUTION.md)

## Generate bindings

Pass the same XML to each side of your protocol. The assembler includes the system core protocol automatically and writes each package to a new directory.

```sh
./assemble.sh ./wlgen tests/echo.xml
./assemble.sh --server ./wlserver tests/echo.xml
```

For example, the [echo protocol](tests/echo.xml) defines a request with a serial number and a string. After registry discovery, the generated helper selects the highest version in the requested range, here 1 through 2.

```blood
let echo = wlgen.demo_echo_v1_bind(mut conn, 1, 2)?
wlgen.demo_echo_v1_request_echo_send(mut conn, echo, 1, "hello")?
let replies = conn.dispatch(1500)?
```

The timeout is in milliseconds. An idle timeout returns an empty batch. The [complete client and server](docs/ECHO.md) show how to check the reply and release resources.

## Built with blood-wayland

[![Wpet walking across the Maré desktop](docs/wpet-mare.gif)](https://levi1queda.github.io/Wpet/)

[Wpet](https://github.com/Levi1Queda/Wpet) is an animated desktop cat for Wayland built with blood-wayland. It uses a generated wlr-layer-shell client, reusable SHM buffers and an xdg-shell fallback, and walks across the Ondas profile on [Maré](https://github.com/Levi1Queda/mare). [Project page](https://levi1queda.github.io/Wpet/)

## For coding agents

Use the [blood-wayland skill](skills/blood-wayland/SKILL.md) for setup and troubleshooting. The [documentation index](llms.txt) links to each task and the [single-file reference](https://levi1queda.github.io/blood-wayland/llms-full.txt) collects the release guides as Markdown.

For searchable examples from `main`, use the [Context7 library](https://context7.com/levi1queda/blood-wayland) with ID `/levi1queda/blood-wayland`. For a short walkthrough pinned to v0.1.3, see [Made with Blood](https://madewithblood.com/p/levi1queda/blood-wayland).

## Developer guides

- [Bindings](docs/BINDINGS.md) — typed calls and decoders, enums, constructors and low-level ABI helpers.
- [Cookbook](docs/COOKBOOK.md) — short programs for the common recipes.
- [Client event loops](docs/LOOP.md) — polling, queue-specific deadlines and double or triple buffering.
- [Server integration](docs/SERVER.md) — credentials, private globals, event sources and SHM pool tracking.
- [Message tracing](docs/BINDINGS.md#message-tracing) — a bounded history of requests and events with payloads omitted.
- [DMA-BUF format tables](docs/DMABUF.md) — announce and read linux-dmabuf feedback formats.
- [Versioning](docs/VERSIONING.md) — 0.x policy, pinning and compatibility.
- [Wayland libraries for Blood](https://levi1queda.github.io/blood-wayland/wayland-libraries/) — compare blood-wayland, Bloodland and bwl, including a two-way window test and nine echo pairs.
- [Compatibility and testing](docs/TESTING.md) — supported configurations, interoperability and benchmarks.
- [Performance](docs/perf/2026-12-27.md) — typed echo with libwayland-blood and C, plus 1080p and 4K SHM delivery. [Earlier Bloodland and stress results](docs/perf/2026-12-26-v0.1.2.md)
- [Changelog](CHANGELOG.md) — release history.

## License

[MIT](LICENSE). Generated bindings retain the original protocol notices.
