# Experimental client ABI for 0.1.6

One C executable uses the official Wayland 1.26.0 headers and runs in two
processes against a private Unix socket. The first process loads the system
client. The second loads a temporary `libwayland-client.so.0` built from
[Blood](../abi/client/client.blood) with a [SysV entry](../abi/client/marshal.S) and nine [ELF data objects](../abi/client/interfaces.S).
Keep this library private. It covers **40 of 86 client exports** on Linux
x86-64 and only the call patterns below. The SDK and the desktop session
do not load it.

## Reproduce

From the repository root, with Blood, Clang, a C compiler, GNU binutils,
pkg-config, Python 3.10+, Bash and the Wayland 1.26.0 development files, run these checks.

```sh
scripts/abi-inventory.py --check --summary
scripts/abi-inventory.py --check > /tmp/wayland-abi.json
tests/client-abi.sh
ABI_WESTON=1 tests/client-abi.sh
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

- Client targets 31/63 functions (1/4 variadic), 9/23 data objects and 39/173 inline helpers.
- Server targets 0/124 functions, 0/23 data objects and 0/96 inline helpers.
- Cursor targets 0/6 functions.
- EGL targets 4/4 functions in its own test.

Every symbol has a test path or `null`. The JSON lists untargeted symbols
per library. With `--client-so FILE --consumer FILE` the script also checks
the actual ELF imports and exports, rejects Wayland dependencies in the
experiment, and lists all 46 missing client exports by name. The test
runner prints that list on each run.

## What the differential checks

[tests/client-abi.sh](../tests/client-abi.sh) creates a temporary workspace,
checks, lints and builds the Blood static archive, then links the private
DSO with hidden runtime symbols. It compiles the [consumer](../tests/abi/client/consumer.c)
**once** using pkg-config for the official client. PIC keeps interface data
in the loaded library. The [peer](../tests/abi/client/compare.py) sets
`LD_LIBRARY_PATH` only in each child's environment. It checks the executable
SHA-256 before each launch and verifies the loaded file against the requested
one. The consumer checks all 40 symbol owners with `dladdr`.

### Default event queue

A socket pair gives the C consumer control of both ends. It hands one
descriptor to `wl_display_connect_to_fd`, checks `wl_display_get_fd` and
verifies ownership after disconnect. The peer splits a message after five
bytes and then delivers two events together. The consumer checks prepare,
cancel, read, EAGAIN while queued, single and batch dispatch, and a
`wl_display_sync` listener. A completion for a destroyed callback must
never reach the next callback in that slot. Retired completions and
internal delete-ID traffic must not block another prepare-read.
A separate peer sends a registry protocol error. Both libraries report
EPROTO, code 37, the registry interface and the offending object ID.

### Repeated client lifecycle

Each library runs 100 iterations by default. Each iteration opens three
independent connections to a private Wayland peer.

1. Discover globals and bind the compositor. Alternate between an explicit
   relative name and `wl_display_connect(NULL)` with WAYLAND_DISPLAY set.
   Check object IDs, classes, interface pointers, display ownership,
   tags, listeners and user data. Negotiate version 3 or 4, process a
   removal, destroy the local proxies and disconnect.
2. Use an absolute path and bind SHM v1 and the compositor. Transfer a
   16-byte memfd via SCM_RIGHTS and close the caller's FD. Create a 2 × 2
   XRGB8888 buffer, destroy the pool, add and subtract rectangles from a
   region, set surface regions, transform and scale. Commit three frames
   on the same surface. Update one pixel only after release. Use both
   damage coordinate systems when supported. Alternate callback and
   buffer-release order. The peer verifies four pixels on every commit.
   The frame listener destroys itself. Detach, commit, destroy and sync.
3. Close the peer during roundtrip. Expect -1 and EPIPE. Check the process
   descriptor count after each of the three disconnects.

The peer checks exact request bytes and live ID uniqueness. IDs need not
match across implementations. The comparison requires identical event
traces, versions, lifecycle order and errors. A successful flush may
report different byte counts because this prototype sends eagerly.

### Real compositor and performance

`ABI_WESTON=1` also runs a [second C program](../tests/abi/client/weston.c)
twice on one private Weston instance. It checks the loaded library, binds
inside the registry listener, verifies ARGB and XRGB formats, creates a
region, commits an empty roleless surface and tears it down. The SHM
pixels are checked by the independent peer above. This Weston check
does not draw a role-bearing window.

The [roundtrip benchmark](PERFORMANCE.md#desktop-bridge-client-abi)
uses the installed libwayland-server on a private socket. Set
`ABI_BENCH_TSV` to a new output file and optionally set `ABI_BASELINE`
to a trusted SDK checkout to include its client in the rotation.

## Implemented boundary

- Linux x86-64 SysV, one thread, one default queue, blocking stream sockets.
  Absolute paths, XDG_RUNTIME_DIR-relative names and explicit descriptor
  adoption work. The WAYLAND_SOCKET environment convention, custom
  queues, timeouts, concurrent reads and inbound FD events are unsupported.
  The caller uses a timeout around the private test.
- A display owns one stable slot per tested role, including one sync callback
  and one surface frame callback. IDs grow monotonically. Reuse a slot only
  after destruction. Listener data and tag storage belong to the caller.
  A listener may bind a global or destroy its own callback. Do not disconnect
  or recursively dispatch inside it. The internal display listener is not
  exposed. Application listener getters are tested on the registry.
- The [decoder](../abi/client/wire.blood) buffers up to 8 KiB across reads
  and limits a single event payload to 4 KiB. The [request path](../abi/client/requests.blood)
  supports only the integer and pointer shapes exercised here. Array
  marshalling and the variadic flags entry use the same encoder. This is
  not a general XML-driven ABI runtime.
- The nine descriptors cover display, registry, callback, compositor,
  region, SHM, pool, buffer and surface. Descriptors include protocol
  methods beyond the tested subset. There is no general seat, output,
  shell or GPU integration. The default SDK still links system libwayland.

## Local evidence

With Blood 0.0.26 and Wayland 1.26.0 on Fedora 45, each library completed
100 registry cycles, 300 SHM frames and 100 peer closures. The open FD
count stayed at three. The release build passed the Blood test, check
and lint, including an uncached run with runtime scrubbing. The original
RC1 consumer also passed unchanged against the new library with the RC1
peer. Its smaller protocol checks one frame per connection.

## Callback safety

The [test adapter](../tests/abi/client/roundtrip_tests.blood) supplies the
dispatch and roundtrip exports and grants `std.Unsafe` for the indirect listener calls.
Only the differential runner assembles it into a temporary workspace.
It runs a focused Blood test for malformed registry events before building
the DSO. The transport declares the callback service and cannot grant
itself this privilege. Keep the consumer and its callback pointers trusted.
No SDK package imports the adapter. Scanner configuration is unchanged.
