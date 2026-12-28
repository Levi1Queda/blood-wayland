# blood-wayland and bwl

Static comparison on 2026-12-26 against [ribelo/bwl at 28213b4](https://github.com/ribelo/bwl/tree/28213b41300e25429f4d813ea17e986a29f09cc2). Both projects target Blood 0.0.23 on Linux x86-64 and use MIT for their own code. Live interoperability was tested against [bwl at 61fefe7](https://github.com/ribelo/bwl/tree/61fefe76a2be861da8c8dadbf5ef705277ae30a8).

## What we measured

Both SDK packages matched all 304 message declarations across the 12 [checked-in bwl protocol modules](https://github.com/ribelo/bwl/tree/28213b41300e25429f4d813ea17e986a29f09cc2/proto) by interface, direction, name and opcode. Both passed Blood check and lint together with this set. The three XMLs outside the installed corpus also matched wayland-scanner metadata in all three generation modes. This test does not compare argument ownership, rendering or live protocol behavior. The independent 60-XML scanner check includes different inputs; its 928 messages cannot be used to rank the projects.

The optional [interoperability test](../tests/interop.sh) built both bwl roles into separate processes. bwl's compositor accepted our client window, resized it from 640×360 to 321×181, completed frames and captured the pixels. Our headless server accepted a bwl client window at 640×360 and verified the frame and close. It uses buffered SHM and no GPU.

## Choosing a library

- **Generic clients and servers.** blood-wayland assembles separate packages from application-selected XMLs. It links system libwayland directly and ships zero C sources. It exposes native queues, explicit poll preparation and cancellation, client credentials, private globals and event sources. The [bwl manifest](https://github.com/ribelo/bwl/blob/61fefe76a2be861da8c8dadbf5ef705277ae30a8/package.blood) uses a single package, its own Blood wire implementation and a small Linux C shim. That removes the libwayland requirement; our packages still depend on it.
- **Bindings.** Both sides generate typed outgoing calls and typed decoders for incoming messages, with enums resolved across XMLs. Our low-level ABI builders and decoders remain available for generic dispatch. The server decoder checks client ownership and object interfaces.
- **Event loops.** Both support integration. The [bwl client](https://github.com/ribelo/bwl/blob/61fefe76a2be861da8c8dadbf5ef705277ae30a8/client.blood) has a poll token and a readiness-driven window step. Our [poll interface](LOOP.md) works on a connection without creating a window.
- **Graphics.** Our SDK handles the [DMA-BUF format table](DMABUF.md) exchange on both sides. Importing buffers into a GPU and rendering remain with the application. [bwl's compositor](https://github.com/ribelo/bwl/blob/61fefe76a2be861da8c8dadbf5ef705277ae30a8/compositor.blood) includes input injection, clipboard, window management, capture and optional linear DMA-BUF support, which is beyond a protocol SDK.
- **Adoption.** Both are public Git repositories with CI. [Ours](https://github.com/Levi1Queda/blood-wayland) uses MIT, pins packages by revision through [local Git export](DISTRIBUTION.md), and runs the full suite in a disposable Fedora 45 container on GitHub Actions. No tag or release exists yet.

## Reproduce the static comparison

Use a local checkout of 28213b4. Put three XML files into one directory. Use [virtual-keyboard-unstable-v1.xml](https://github.com/swaywm/wlroots/blob/0855cdacb2eeeff35849e2e9c4db0aa996d78d10/protocol/virtual-keyboard-unstable-v1.xml), [wlr-screencopy-unstable-v1.xml](https://github.com/swaywm/wlr-protocols/blob/b010a03648b88d143236de193bddbfea0c08bc84/unstable/wlr-screencopy-unstable-v1.xml) and [wlr-virtual-pointer-unstable-v1.xml](https://github.com/swaywm/wlr-protocols/blob/b010a03648b88d143236de193bddbfea0c08bc84/unstable/wlr-virtual-pointer-unstable-v1.xml). The other inputs come from Wayland 1.26.0 and wayland-protocols 1.50.

```sh
tests/compare-bwl.sh /path/to/bwl /path/to/extra-xml
tests/interop.sh /path/to/bwl
```

The comparison script reads the generated comments and opcode declarations in that revision and never executes the other project's code. Future changes to the generator format may require adapting the parser.
