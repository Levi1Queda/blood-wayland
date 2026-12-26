# Compatibility and testing

The supported ABI is little-endian Linux x86-64. The reference configuration uses Blood 0.0.23, libwayland 1.26.0 and wayland-protocols 1.50. Older library versions and other architectures are unverified. Pin generated packages by revision while the API is in preview.

| Environment | Coverage |
| --- | --- |
| Private Blood client and server | Registry, queues, resource reuse, file descriptors, SHM, DMA-BUF format tables, typed decoders and protocol errors |
| Independent C peers | Version negotiation, echo, object and descriptor transfer, resize and delayed buffer release |
| bwl 61fefe7 | Window, resize, frame and release in both directions over private sockets |
| Cage with Pixman | Isolated xdg-shell window, frame completion and shutdown |

The client supports one reader per connection. Dynamic `new_id` is supported for registry binding. The SHM row reader accepts XRGB8888 and ARGB8888. See the [client](LOOP.md) and [server](SERVER.md) guides for ownership rules.

## Run the suite

In addition to the [quick start requirements](../README.md#quick-start), install Git, a C compiler and `wayland-scanner`. Run from the project root.

```sh
tests/verify.sh
BLOOD_NO_VERDICT_CACHE=1 BLOOD_RT_SCRUB=1 ALL_PROTOCOLS=1 tests/verify.sh --release
scripts/test-distribution.sh
```

The verifier builds a fresh scanner and compares generated metadata with the system scanner. It checks both packages as Git dependencies and runs independent C peers on private sockets. The release profile also compiles and runs the programs in the [echo guide](ECHO.md).

Use `--headless` to add an isolated Cage session. Only `--live` queries your current Wayland registry. Use `PROFILE_ALLOC=1` to profile allocations in the multi-client test.

## Interoperability with bwl

The optional cross-test takes a local checkout of [ribelo/bwl](https://github.com/ribelo/bwl). It builds both of its roles from the checked-in sources and exchanges windows with the Blood client and server over private sockets, without installing anything.

```sh
tests/interop.sh /path/to/bwl
```

## Benchmark

Run `tests/compare.sh` to measure all four combinations of Blood and C clients and servers. Each pair exchanges 1,024 warmup requests and 8,192 timed requests over a private socket. The client checks each reply. The script reports the minimum, median and maximum time per echo across seven runs for batches of one and 32.

Compare runs on the same hardware under similar load. These timings measure protocol overhead and scheduling. Rendering runs outside this benchmark.

`tests/bench.sh` groups the reproducible sections: `echo` runs the comparison above, and `scanner` times generation over the installed 60-file corpus. Set `BENCH_CPU=8` to pin both to one logical CPU. The current baseline is in [December 2026](perf/2026-12-26.md).
