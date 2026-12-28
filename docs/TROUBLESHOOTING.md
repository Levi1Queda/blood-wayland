# Troubleshooting

Start with `./bwl doctor`. This is offline. `./bwl doctor --live`
opens the chosen display to check global versions. `./bwl inspect --json`
includes device information. Review it before sharing.

- **Cannot connect.** Verify XDG_RUNTIME_DIR, the socket owner and
  WAYLAND_DISPLAY. WAYLAND_SOCKET takes precedence even with a named
  display in libwayland. Use a clean private environment for tests.
- **MissingGlobal or Version.** Check `c.global_version(name)`. The
  application layer requires compositor v4 and SHM. A panel falls back
  to xdg-shell. Fractional scale requires both viewporter and fractional
  scale. Unsupported optional operations return false or Unsupported.
- **No first frame.** Process configure and commit via App.poll. Wait
  for App.ready and use the latest physical size. Keep a dirty flag
  across a false submission. A compositor may throttle hidden surfaces.
- **Wrong input or duplicate text.** Use the transmitted keymap and
  modifier masks. Dispatch only pressed and repeated keys to XKB.
  During IME composition, apply pending edits once on done and avoid
  inserting the same text through two input paths.
- **Stalled paste.** Enable clipboard before focus, obtain a fresh focused
  input serial for writes and continue polling both source and receiver.
  A source that exits loses its selection. The UTF-8 adapter accepts pipes,
  rejects regular files and cancels at 1 MiB or ten seconds.
- **Protocol failure.** Capture object IDs before destruction and query
  protocol_error before closing. Enable bounded traces on the failing
  connection. The CLI probes only its own session. Keep WAYLAND_DEBUG
  off when handling private data.
- **Locked generation fails.** Inspect XML changes before regenerating
  bwl.lock. Use a new output directory for assembly. Keep scan, shared
  and the selected templates from one checkout. Use a matching WL_SCAN.
- **Compiler selection.** Check `blood --version` from the SDK and the
  generated workspace. For an existing 0.0.25 binary set
  `BLOOD_TOOLCHAIN=local` and place its directory first on PATH. Keep
  its matching std-store next to it. Clear an inherited BLOOD_DB before
  switching projects.
- **Driver limitations.** `tests/egl.sh --release` checks the GPU and
  software driver. For a linked Cube executable, BLOOD_CUBE_SOFTWARE=1
  bypasses EGL drawing. If EGL libraries are absent, build a wlrender
  application. `tests/gpu.sh` additionally needs native fence support.
- **Private server becomes unresponsive.** Drain pending events before
  sleeping, keep per-client limits and call Desktop.refresh after policy
  changes. Test short reads and disconnects with tests/compositor.sh.
