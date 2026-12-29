# Experimental client ABI for 0.1.6

One C executable uses the official Wayland 1.26.0 headers and runs in two
processes against a private Unix socket. The first process loads the system
client. The second loads a temporary `libwayland-client.so.0` built from
[Blood](../abi/client/client.blood) with a [SysV entry](../abi/client/marshal.S) and six [ELF data objects](../abi/client/interfaces.S).
Keep this library private. It covers **14 of 86 client exports** on Linux
x86-64 and only the call patterns below. The SDK and the desktop session
do not load it.

## Reproduce

From the repository root, with Blood, Clang, a C compiler, GNU binutils,
pkg-config, Python 3.10+, Bash and the Wayland 1.26.0 development files, run these checks.

```sh
scripts/abi-inventory.py --check --summary
scripts/abi-inventory.py --check > /tmp/wayland-abi.json
tests/client-abi.sh
```

Use `tests/client-abi.sh 2` for a short run with both version choices.
The runner checks only the client inventory. The full inventory also reads
the server, cursor and EGL headers and libraries. The separate
[window test](../tests/egl-abi.sh) is never run by the client test.

## Frozen reference

[abi-inventory.py](../scripts/abi-inventory.py) joins public declarations
from the Clang C11 AST with the dynamic symbols from `readelf`. It records
the SONAME, direct dependencies, pkg-config version, function signatures,
variadic flag, ELF symbol versions, data sizes, interface versions from
`wayland.xml`, typedefs, and record sizes, alignments and field offsets.
Inline helpers have their own signatures and lists of referenced Wayland
declarations. The script checks the headers and pkg-config versions.
EGL uses its own pkg-config version 18.1.0 in this release.

The JSON is sorted and contains no timestamps, build paths or addresses.
`--check` compares [SHA-256 fingerprints](../tests/abi/client/reference.sha256)
of the SONAME, exports, helpers, typedefs and layouts. It leaves out code
sizes, distro-specific linkage and test assignments. A different Clang
type spelling can also change a fingerprint. Inspect the unfiltered JSON
without `--check` before accepting any change.

Fractions count symbols targeted by experimental ABI tests. They say
nothing about protocol coverage or the number of C calling patterns
supported. Variadic functions are included in the function totals.
Inline helpers are excluded from ELF totals.

- Client targets 8/63 functions (1/4 variadic), 6/23 data objects and 20/173 inline helpers.
- Server targets 0/124 functions, 0/23 data objects and 0/96 inline helpers.
- Cursor targets 0/6 functions.
- EGL targets 4/4 functions in its own test.

Every symbol has a test path or `null`. The JSON lists untargeted symbols
per library. With `--client-so FILE --consumer FILE` the script also checks
the actual ELF imports and exports, rejects Wayland dependencies in the
experiment, and lists all 72 missing client exports by name. The test
runner prints that list on each run.

## What the differential checks

[tests/client-abi.sh](../tests/client-abi.sh) creates a temporary workspace,
checks, lints and builds the Blood static archive, then links the private
DSO with hidden runtime symbols. It compiles the [consumer](../tests/abi/client/consumer.c)
**once** using pkg-config for the official client. PIC keeps interface data
in the loaded library. The [peer](../tests/abi/client/compare.py) sets
`LD_LIBRARY_PATH` only in each child's environment. It checks the executable
SHA-256 before each launch and verifies the loaded file against the requested
one. The consumer checks all 14 symbol owners with `dladdr`.

Each process repeats the following sequence 100 times by default.

1. Connect to an absolute private socket path. Create a registry and attach
   a listener. The peer checks the request and the first display sync.
2. Announce `wl_shm` and `wl_compositor`, varying the compositor name and
   alternating versions 6 and 3. The peer writes the first header in two
   parts, completes the callback and sends `delete_id`.
3. Bind the selected compositor at the lower of the advertised version and 4.
   The peer checks the bytes of the bind, including name, interface, version
   and new ID. During the second sync it withdraws the SHM global. It leaves
   the last callback ID unrecycled until disconnect.
4. Destroy compositor and registry, then disconnect. The trace records the
   order in which these local calls return. Neither proxy sends a destructor
   request here. The peer checks for EOF without extra requests.
5. Repeat discovery on a second connection, also binding `wl_shm` v1.
   Require the XRGB8888 format event. Create a 16-byte memfd and a shared
   mapping. Close the original descriptor after pool creation, construct
   a 2×2 buffer with stride 8 and destroy the pool. Write four pixels that
   vary with the global name. Attach, damage and commit the surface.
   The peer receives one FD via SCM_RIGHTS, maps it read-only and compares
   all pixels after commit. It sends one `wl_buffer.release`. The consumer
   checks its identity and count before unmapping. The peer verifies buffer
   and surface destruction on the wire before the final sync.
6. On a fresh connection the peer closes after reading the sync request.
   The consumer checks for `-1`, `errno == EPIPE` and
   `wl_display_get_error() == EPIPE`. After **each** disconnect it requires
   the original open descriptor count from `/proc/self/fd`.

The comparison keeps callback order, arguments, negotiated versions,
destruction order, errors and descriptor counts. Client-selected object IDs
can differ. The peer validates them on the wire. Successful roundtrips are
compared by success and observed callbacks, since the dispatch count can
depend on batching. The test does not measure heap growth or prove when the
reference frees its internal allocations.

## Local evidence

On Fedora 45 x86-64 with Blood 0.0.26, Clang 23.1.8 and GCC 16.2.1, the
release build passed check and lint with no findings. With
`BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1`, both processes completed
100 registry cycles, 100 SHM frames and 100 peer closures each, with three open descriptors
before and after. Their executable SHA-256 was
`271053f88e612085e04a236ddc73779d8205e162938f96336d1905e255117b81`.
Two full inventories were byte-identical. The executable hash identifies
that build only. The runner uses the selected local compiler in an isolated
workspace.

## Implemented boundary

- `wl_display_connect`, `wl_display_roundtrip`, `wl_display_get_error` and
  `wl_display_disconnect` operate on a blocking AF_UNIX stream. Blood sends
  requests immediately and [decodes frames](../abi/client/wire.blood) up to
  4,096 payload bytes. The runner supplies an external timeout. There is no
  default display lookup, socket adoption, event queue, inbound FD handling
  or general protocol error decoder.
- `wl_proxy_add_listener`, `wl_proxy_get_version` and `wl_proxy_destroy`
  use a fixed set of slots per display, one each for registry, compositor,
  SHM, pool, buffer and surface. Listeners cover registry, SHM and buffer.
  The caller keeps valid ABI pointers, listener storage and user data alive.
  Callback strings are borrowed until return. Use one thread, with no
  reentrant mutation or disconnect during callbacks. Destroy retires the
  slot. Disconnect frees the display allocation. Object IDs grow monotonically.
- `wl_proxy_marshal_flags` supports the official 1.26.0 inline calls for
  registry creation, binding compositor and SHM, creating a surface, pool
  and buffer, attach at (0,0), damage, commit and the three wire destructors.
  The [assembly entry](../abi/client/marshal.S) passes the six integer
  argument registers and a pointer to the first stack argument to Blood.
  Blood reads only the slots used by each tested signature. This requires
  System V AMD64. Arbitrary variadic calls and other opcodes are unsupported.
- The six data symbols are `wl_registry_interface`, `wl_compositor_interface`,
  `wl_shm_interface`, `wl_shm_pool_interface`, `wl_surface_interface` and
  `wl_buffer_interface`. Their method lists describe the protocol. Only
  the subset above is callable. Private region, callback and output
  descriptors carry identity only.
- The SHM proof covers one outgoing FD, one XRGB8888 buffer and one commit
  per connection. The peer reads shared memory directly. It does not
  composite a desktop, assign a surface role or verify physical presentation.

## Callback safety

The [test adapter](../tests/abi/client/roundtrip_tests.blood) supplies the
roundtrip export and grants `std.Unsafe` for the indirect listener calls.
Only the differential runner assembles it into a temporary workspace.
It runs a focused Blood test for malformed registry events before building
the DSO. The transport declares the callback service and cannot grant
itself this privilege. Keep the consumer and its callback pointers trusted.
No SDK package imports the adapter. Scanner configuration is unchanged.
