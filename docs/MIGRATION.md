# Moving from 0.1.7 to 0.1.8

Use Blood 0.0.28. Regenerate the client and server packages from the same
tag and refresh the consumer lockfile. The default window path still uses
SHM. Repeated preferred scale events no longer emit redundant resize events.

For [GPU presentation](EXTERNAL-RENDERER.md), choose external rendering
when creating the window. Keep the borrowed Wayland handles alive until
the renderer shuts down. The [NV12 and timeline helpers](EGL.md) are
optional. The separate Desktop Bridge demo still uses Blood 0.0.26.

# Moving from 0.1.5 to 0.1.6

Keep Blood 0.0.26. Export both generated packages from the same checkout,
update the package revisions and refresh the consumer lockfile. The normal
window and server paths continue to use system libwayland. No ABI experiment
or UI source is required for a standard application.

The nested desktop waits for the first parent configure before serving
clients. During output removal, a stranded toplevel returns to the primary
and its interactive move or resize ends. The demo implements its own
policy for power-off. Applications remain responsible for that policy.

See the [UI adapter](UI-ADAPTER.md) and [client ABI limits](CLIENT-ABI.md)
before opting into either experiment.

# Moving to 0.1.5

Use Blood 0.0.26 for the workspace. Earlier benchmark results retain their original compiler versions. Reassemble both sides and update the generated dependency pins together.
Regenerate the bwl lock file after reviewing the expanded protocol set.
Normal callers can keep passing Vec values to `Connection.send` and
`Server.send`. The argument is now a borrowed slice, so code that stores
an exact method signature should use `[Value]`. Timed dispatch is unchanged.
Keep passing complete images to `present_damage` and retain the union of
dirty rectangles until submission succeeds. Use `present` for a full update.

The [experimental native window](NATIVE.md#experimental-native-window),
[sealed pool reads](SERVER.md#optional-sealed-pool-reads) and
[privileged desktop controls](COMPOSITOR.md#virtual-outputs-and-private-controls)
are opt-in. The normal wlwindow.App still uses libwayland.
Select `SDK_NATIVE_WINDOW=only` for a standalone NativeWindow client,
or `SDK_NATIVE_WINDOW=1` to keep both window APIs available.
The optional compositor policy field `scale_120` defaults to zero.
Enable it for [viewport and fractional-scale negotiation](COMPOSITOR.md#viewport-and-fractional-scale).

# Moving from 0.1.3 to Desktop Ready

0.1.4 is a developer preview release. Keep your old SDK checkout and generated
commits while evaluating it. Regenerate into a new directory.

1. Record the XML files, package commits, callback grants and compiler
   used by the working application. The workspace still pins 0.0.23.
2. For bindings, run `scripts/export-local-git.sh NEW_DIR XML...` with the
   same protocol set. The assembler adds the core. Replace both Git URLs
   and revisions with the new values, then run `blood pkg lock`,
   `blood check`, `blood test` where tests exist, and build your entry.
   [Distribution](DISTRIBUTION.md) lists the FFI and callback grants.
3. Keep `Connection.dispatch` and `Server.dispatch` for owned vectors.
   Existing generated names and the low-level API remain available.
   To opt into storage reuse use `Batch.new()`, `dispatch_into` and
   `batch.events()`. Use `send_args` with a borrowed array on hot paths.
4. Run a private smoke test and exercise a resize, pending release,
   descriptor handoff and exit. For applications adopting wlwindow,
   transfer a fresh connection to App, and remove the old manual dispatch,
   ack and buffer loops for surfaces managed by App.

## Extension XML and lockfiles

The workspace and compositor packages now use [client.list](../protocols/client.list)
and [server.list](../protocols/server.list). Reassemble both when upgrading
from an earlier Desktop Ready snapshot. Review and regenerate bwl.lock
because the SDK XML inputs changed. Low-level assemble.sh continues to
accept a minimal core-only set. New policy fields have defaults. Leave
workspaces, foreign_toplevels and gestures disabled until the shell opts in.

## Compatibility details

- The repository workspace owns the Blood pin. Standalone copies of the
  scanner can select a different compiler unless explicitly pinned.
- Generation emits more documentation. Exact source hashes and Git
  commits change even when the wire protocol does not. Address semantic
  errors from `wl-scan --validate` before updating a lock. Use
  `--compare` to examine protocol changes. Diagnostics now include
  line and column as well as the byte offset.
- TraceEntry has a defaulted `time_ns` field. Use `..` in structural
  patterns where additional fields should be ignored. Trace output omits
  payloads but still exposes timing and metadata.
- New callback limits default to 65,536. Tune the client event limit or
  server request limit explicitly for unusually large batches. Validate
  custom files against signed offset bounds and send complete images
  to the mapped swapchain. A ready flag does not permit reuse after close.
- The optional packages require their documented XML sets. Existing
  bindings do not gain EGL, GLES or XKB link dependencies. The experimental
  native backend has different message, lifetime and backpressure APIs.
- Roll back by restoring the old pair of package commits, manifest and
  lockfile together. No project migration is performed automatically.

Local checks used an unmodified copy of Mar Morto's sources with new
generated Git packages and a separate Wpet workspace assembled from its
existing app sources. Their original checkouts and pins are independent.
