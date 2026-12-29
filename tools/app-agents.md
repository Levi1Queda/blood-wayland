# Blood Wayland app

This project was generated with Blood Wayland @SDK_VERSION@. Read
`skills/blood-wayland/SKILL.md` in the checkout that contains `bwl`. If the
project moves, update `BWL` below to point to that SDK revision. Check
`bwl.lock` for the SDK and XML inputs when it exists.

Run from this project directory.

```sh
BWL=@BWL@
"$BWL" version
"$BWL" doctor --json
"$BWL" -C . generate
"$BWL" -C . build --locked
"$BWL" -C . test --locked --headless --json
```

- For an existing lock, start with the locked build. Run `generate` for
  a new project or after an intentional input change. Review the lock diff.
- A `null` value from `doctor --json` names a missing prerequisite. See
  the SDK's `README.md` for the supported toolchain and Wayland packages.
  If the required Blood compiler is already available in another directory,
  put that directory on `PATH`.
- Edit `app/main.blood` to change the window. If you change its first-frame
  colors, update the matching `headless.pixels` expectations in `bwl.json`.
  A mismatch reports the expected and actual RGB at each checked point.
- If the first frame times out, follow `docs/TROUBLESHOOTING.md` in the SDK.
  Check configure, acknowledgment, redraw and first buffer commit in order.
