# Moving from 0.1.3 to Desktop Ready

0.1.4 is a development build. Keep your old SDK checkout and generated
commits while evaluating it. Regenerate into a new directory. There is no
0.1.4 tag in these instructions.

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
