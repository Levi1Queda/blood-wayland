# Using Blood with libwayland 1.26.0

The Blood packages call the same system libraries as a C application. The comparison below measures the additional work of using generated bindings, checked handles and owned event batches. It also identifies C features that still require direct use of libwayland.

## Protocol generation

The official `wayland-scanner` produces C headers and protocol metadata. The [Blood scanner](../scan/emit.blood) generates Blood definitions, argument builders, decoders and optional runtime descriptors. Its catalog connects references across XML files. The scanner itself only needs the Blood standard library. The assembled packages need the corresponding libwayland shared library.

The [verification script](../tests/verify.sh) feeds the same files to both scanners. On Fedora 45 with wayland-protocols 1.50 the corpus included core, 58 installed protocol XMLs, four [bundled wlr protocols](../protocols/README.md) and the local echo fixture. The [comparison](../tests/protocol.awk) checks all three Blood output modes against the metadata from `wayland-scanner -s private-code`.

- 202 interface declarations matched by name and version.
- 1,003 messages matched by name, direction, opcode, signature and interface references for each argument.
- 63 copyright notices matched after whitespace normalization. The local echo fixture has no notice.

The official scanner's strict mode performs DTD validation. The Blood scanner understands the supported Wayland XML vocabulary and has no DTD validator. Use trusted XML. The comparison covers the listed fields and files. Runtime tests use a smaller set of protocols.

## Client and server

**Client.** [wlgen](../client/client.blood) owns the connection, registry, proxies and received file descriptors. It negotiates versions, validates requests and returns copied values with a bounded wait. It also exposes [poll integration](LOOP.md), native event queues, socket adoption and protocol error details. The [C client API](https://wayland.freedesktop.org/docs/html/apb.html) supports coordinated readers across threads. The Blood connection has a single reader and owns its queues until shutdown.

**Server.** [wlserver](../server/server.blood) supports multiple clients, socket pairs, automatic socket naming, globals, resource generations, typed constructors, event delivery and integration with an external loop. [Server integration](SERVER.md) covers peer credentials, private globals, protocol errors, timers, signals and descriptor sources. The SHM reader supports five packed formats with optional sealed-pool mappings. The [C server API](https://wayland.freedesktop.org/docs/html/apc.html) also provides arbitrary global filters, native SHM mappings and protocol logging.

**Lifetime and ordering.** C callbacks can respond immediately using borrowed arguments. Blood copies incoming data during callbacks and returns a batch. A later request in that batch can already have destroyed the target or an object argument. Check both before replying. A display sync callback can arrive before an application reply. Clients should wait for the expected event.

**Native imports.** With `nm` available, [tests/compare.sh](../tests/compare.sh) checks that each declared Wayland function is present in its system library. The client imports 22 of 63 exported `wl_*` functions and the server 42 of 124 on this machine. These are counts of directly used symbols. They include shared utilities and alternative C entry points. One generic marshal call serves many generated requests, so these numbers cannot express protocol coverage.

## 0.1.0 preparation measurements

The original local tree was copied before editing. Both trees ran `tests/compare.sh` on the same host with the same compiler, XML and release settings. The columns below show median microseconds per checked echo. Each result uses seven runs of 8192 echoes after 1024 warmups. The CPU 8 columns repeat the comparison with `taskset -c 8 tests/compare.sh`.

| Client / server | Batch | Original | Updated | Original CPU 8 | Updated CPU 8 |
| --- | ---: | ---: | ---: | ---: | ---: |
| C / C | 1 | 31.979 | 25.541 | 15.665 | 15.144 |
| Blood / C | 1 | 34.945 | 24.084 | 16.696 | 15.752 |
| C / Blood | 1 | 37.658 | 28.792 | 17.443 | 16.527 |
| Blood / Blood | 1 | 37.451 | 24.062 | 19.214 | 17.902 |
| C / C | 32 | 3.438 | 1.730 | 1.235 | 1.199 |
| Blood / C | 32 | 6.318 | 1.750 | 1.694 | 1.594 |
| C / Blood | 32 | 6.181 | 2.988 | 2.077 | 1.700 |
| Blood / Blood | 32 | 8.729 | 2.849 | 2.556 | 2.144 |

The unchanged C control also got faster. On CPU 8, Blood batch times ranged from 2.544 to 3.053 µs before and 2.090 to 3.119 µs after. These ranges overlap. The measurements support further profiling and give no guarantee of faster application rendering.

In a separate controlled experiment on the same 10,000-cycle multi-client workload, `blood profile multi.main --alloc --release` attributed approximately 420,000 allocations to the two runtimes' `load_words` functions. Using fixed arrays for fixed-size ABI reads reduced total tracked allocations from 1.11 million to 192,600 and allocated bytes from 75.1 to 30.2 MiB. We retained the live client lookup, resource generation checks and callback copies of variable-length data. Client lookup still scales linearly with connected peers. Profiling counts Blood runtime allocations and excludes native library memory.

Run `PROFILE_ALLOC=1 tests/verify.sh` for the current workload. It includes 128 additional reconnects and the expanded server and queue tests. This run recorded 269,400 allocations, 40.5 MiB and 138 buffer copies.

## Earlier developer preview measurements

```sh
ALL_PROTOCOLS=1 tests/verify.sh --release
tests/compare.sh
```

The benchmark compiles the [C reference peers](../tests/bench/peer.c) with GCC 16.2.1 and `-O3`. It builds the [Blood client](../tests/bench/main.blood) and [example server](../examples/echo-server/main.blood) with Blood 0.0.23 and `--release`. All four client/server combinations use the same [echo v2 XML](../tests/echo.xml), libwayland 1.26.0 and a fresh Unix socket pair. It never connects to the desktop.

Each process pair warms up with 1,024 requests. The client then times 8,192 requests with a serial and the same seven-byte string. It checks every reply in order. Setup, compilation, registry discovery and teardown are outside the timed section. Each configuration runs seven times with rotating pair order. Results are microseconds per validated echo, summarized across the seven run averages. A batch of one measures request/reply latency. A batch of 32 measures time per echo with 32 requests in flight, including the wait for the final reply in each batch.

### Fedora 45 x86-64, Ryzen 5 PRO 4650U, 2026-12-26

Default scheduling, in microseconds per echo.

```text
client   server   batch        min     median        max
C        C            1     28.830     32.815     38.131
Blood    C            1     32.517     36.489     41.892
C        Blood        1     35.911     38.139     46.034
Blood    Blood        1     28.865     38.149     46.557
C        C           32      2.349      5.074      5.247
Blood    C           32      3.347      3.787      7.603
C        Blood       32      3.475      5.004      8.238
Blood    Blood       32      4.751      8.011      9.049
```

With both sides in Blood the median was 5.33 µs higher for a single echo and 2.94 µs higher per echo in batches. Many ranges overlap. The mixed client/server results vary too much to rank the two wrappers.

As a sensitivity check, the same command under `taskset -c 8 tests/compare.sh` restricted only the benchmark and its child processes to one logical CPU.

```text
client   server   batch        min     median        max
C        C            1     14.898     23.615     25.791
Blood    C            1     16.016     23.631     26.953
C        Blood        1     16.887     21.912     29.583
Blood    Blood        1     18.462     30.543     31.118
C        C           32      1.195      1.743      2.050
Blood    C           32      1.685      2.299      2.782
C        Blood       32      2.036      2.413      3.449
Blood    Blood       32      2.535      4.238      4.318
```

Scheduling changes the result substantially. These numbers characterize the tested machine and a small request/reply workload. They do not predict frame rates, rendering time, memory consumption or performance across desktops. Profile the shared encoder, callback copies and resource lookups before changing ownership rules.
