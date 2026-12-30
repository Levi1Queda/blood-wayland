# Why did the first Wayland window stay blank?

Blood Wayland is a Wayland SDK for the Blood language. In this 0.1.8 pilot
one client skips one request. On both compositors the client loses its
connection before the first frame callback. **Weston identifies the unconfigured surface. The private Blood
compositor closes the connection without a protocol code.**

## Reproduce in a terminal or CI

Use the checkout containing this pilot on Linux x86-64 with the
[SDK prerequisites](../README.md), Blood 0.0.26 on PATH, Python 3 and
Weston with its headless backend, Pixman and kiosk shell. No desktop or
GPU is needed. From the SDK root run

```sh
python3 tests/first_window.py
```

The [runner](../tests/first_window.py) creates a separate `bwl init` app,
copies in the [instrumented client](../tests/first_window/main.blood),
generates the lock and builds once with `bwl build --locked`. It runs
that executable four times on private connections. Only `--omit-ack`
changes the client path. The two errors on stderr are expected.

Observed stdout on Fedora 45 with [these versions](RELEASE.md#018-first-window-pilot).

```text
PASS private valid    commit.empty -> configure 1 xdg_surface#9 -> ack_configure 1 -> attach -> commit.buffer -> frame.done | complete pixels #140f14 #ff3045
PASS weston  valid    commit.empty -> configure 1 xdg_surface#7 -> ack_configure 1 -> attach -> commit.buffer -> frame.done | complete
PASS private omit-ack commit.empty -> configure 1 xdg_surface#9 -> attach -> commit.buffer | disconnect
PASS weston  omit-ack commit.empty -> configure 1 xdg_surface#7 -> attach -> commit.buffer | protocol_error xdg_surface#7 code=3 unconfigured_buffer
```

`PASS` means the observation matched the test. Object IDs and serials can
vary. The private compositor also verified focus, SHM buffer release and
close. Its 320 × 180 render matched RGB `#140f14` at (0, 0) and `#ff3045`
at (160, 90). Only those samples were checked. On both servers
`frame.done` proves receipt of the requested callback. Weston pixels
and physical presentation were not measured.

## Locate the bug

The [existing smoke](DEVTOOLS.md#verify-your-first-window) reported
`stage=first_frame` and “Check configure, acknowledgment and the first
buffer commit” when run without the ACK. Three possibilities remained.

Read the two failing traces from left to right. The client **received**
`configure 1` and **queued** a buffer commit. It skipped
`ack_configure 1` in between. A queued request alone cannot prove
server acceptance. Before closing the connection the client reads
`Connection.protocol_error()`. Weston's code 3 on the configured
`xdg_surface#7` means `unconfigured_buffer` in
`stable/xdg-shell/xdg-shell.xml`. The missing request in the trace
explains that code in this experiment.

**Fix the client first.** Send `ack_configure` with the received serial
before the responding buffer commit. The valid runs show the result.
For the private server, investigate the [commit guard](../compositor/surface.blood)
and [disconnect in reject](../compositor/dispatch.blood). The generic
transport failure alone cannot establish the cause.

## Use it in your CI

```sh
python3 tests/first_window.py --json > first-window.json
```

Keep the JSON even on failure. Exit zero requires all four expectations.
For a row with `matched: false`, compare `trace` and `last_stage` with its
control, then check `status` and any `protocol_error`. A `timeout`, `crash`
or `disconnect` cannot satisfy the Weston error check. If the client
completed but `smoke_ok` is false, check the private `message` and
`frame.pixels` for the expected and actual colors.

This tests one instrumented XDG toplevel with an XRGB8888 SHM buffer.
It cannot inspect arbitrary applications. To try a regression in a fork,
remove the ACK block from the client and rerun. Both `valid` rows should
now fail. Restore the block and verify all four rows again.
