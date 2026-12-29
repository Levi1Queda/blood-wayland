# Optional Blood UI adapter

The [wlui package](../ui-adapter/package.blood) is an experiment for 0.1.6.
Only the [private integration runner](../tests/official-ui.sh) adds it and
the official UI to a temporary workspace. The standard SDK and scanner
keep their existing package sets.

## Run the check

The [Desktop Bridge launcher](../examples/desktop-bridge.sh) fetches the
pinned source revision if `BLOOD_UI_SOURCE` is unset. Run it from the SDK root.

```sh
./examples/desktop-bridge.sh --headless --verify
```

### Existing checkout

Use the [Linux SDK prerequisites](../README.md#quick-start), Blood 0.0.26
on PATH and a local Git repository containing the official
[UI revision 5e39bf1df33b6f948a10ad29dc8060682bf0233d](https://github.com/anomalyco/blood/tree/5e39bf1df33b6f948a10ad29dc8060682bf0233d/pkg/ui).
From the SDK root, pass the repository directory, including for a bare clone.

```sh
tests/official-ui.sh /path/to/blood
```

The runner checks the compiler version outside the SDK workspace and builds
a private scanner from the checkout. It uses `git archive` on the six pinned
package trees, including the UI subpackages, and ignores upstream working
tree edits. It builds a consumer and a compositor in separate packages.
Both processes use a new runtime directory and private socket. No running
display or GPU is required.

The runner enables the extra ABNT2 test when `pkg-config --exists xkbcommon`
succeeds and `/usr/share/X11/xkb/symbols/br` exists. It uses the existing
[wlxkb](../input/xkb/keyboard.blood) package and the system C.UTF-8 compose
table. Otherwise it reports a skip and keeps the two base input tests and
the socket test. Only the temporary manifests receive the XKB FFI grant.

For a separate compatibility check with **Blood 0.0.23** already on PATH,
use the same UI revision and opt in explicitly.

```sh
tests/official-ui.sh --compat-0.0.23 /path/to/blood
```

## Connect a window

Implement `ui.App<Msg>` as in the [counter](../tests/official-ui/client.blood).
Keep a separate model and `wlui.Surface.open<Msg>(id)` for each window
returned by `wlwindow.App.window`. Defer `surface.close()` to release its scene.
Feed each poll batch to each surface, then try presenting once per window.

```blood
for e in app.poll(500)? {
    surface.event(mut model,e)
}
let submitted = surface.present(mut app,mut model)?
```

- [Surface](../ui-adapter/surface.blood) routes logical pointer positions,
  primary button transitions and focused key presses to the official scene.
  The engine owns hit testing, focus traversal and message dispatch. Losing
  keyboard focus resets modifiers and cancels pointer capture. The scene
  retains the focused control. Key releases and repeats do not activate it.
- Presentation waits for `app.ready(id)`. It uses the latest logical size for
  layout and the physical size for the canvas. Scale is in 120ths. The
  adapter sends a monotonic tick when the scene requests work and retries
  a pending image if submission returns false. The caller controls polling.
- [Software](../ui-adapter/software.blood) implements `ui.engine.Backend`
  with `wlrender.Canvas`. It paints enabled button targets, including the
  projected single-line field, the keyboard focus border and centered bitmap
  labels. The scene uses instant motion and `ui.OutlineText` metrics.

## Optional XKB input

The runner copies [the XKB extension](../ui-adapter/xkb/input.inc) into
`wlui` as a Blood source file when the prerequisites are present. Keep one
`wlxkb.Keyboard` per surface. Under `provide { wlxkb.Xkb }`, call
`surface.xkb_event(mut model,mut keyboard,e)?` once per event in place of
`surface.event`. Defer `keyboard.close()`. The extension updates keymaps
and modifier masks, routes printable text to the focused field, and leaves
navigation and activation to the scene. Focus loss cancels composition.

The [extra test](../ui-adapter/xkb/counter_tests.inc) switches from US to
`br(abnt2)` via a keymap event and checks Shift+Ç and Backspace. It feeds
evdev 30, 39, 40, 30 and 24 to libxkbcommon and checks the field after each
press and release. The dead tilde leaves `aç` unchanged until the next A
produces `açã`. The final O completes `ação`. A second pending tilde is
cancelled across blur and refocus. The test uses synthetic window events
and real XKB translation in a separate scene, outside the socket frame count.

## What the test proves

Two focused tests check cancellation, foreign window IDs, delayed input,
reverse traversal and a synthetic UTF-8 commit of `ação`. The [server](../tests/official-ui/server.blood)
then drives two windows with the same declaration and separate state.

1. At 125%, click plus in A. Tab to the title and use Backspace to change
   `ação!` to `ação`. Tab to minus and press Enter. Use Shift+Tab twice to
   return to plus and press Space. Click minus and plus.
2. Drop focus with Shift held, release Shift away from A, restore focus
   and press Enter. A reaches 2. B stays at 0 with its original title.
3. Send 100 alternating size requests before completing each pending frame.
   A alternates between 288 × 144 and 240 × 120 points. Both windows switch
   from 125% to 150% and finally 100%. A submits 111 frames. B submits three,
   one at each scale. A moves to the secondary output, tabs to the title on
   frame 12, returns to plus with Shift+Tab and moves back to the primary
   when the secondary powers off.

The client checks the presented layout, focus, title, scale and counter.
The compositor reads its own SHM snapshots. It checks buffer sizes and a
5 × 7 grid for the initial button signs and, on every frame, the count,
the second scale digit and the final title character. A glyph mismatch
reports the window, frame, buffer coordinates and expected and actual RGB.
The test also samples the composited background, button fills, hover and
focus borders. These are targeted pixel checks.

## Local evidence

Blood 0.0.26 (`#9278c48e`), Clang 23.1.8, libxkbcommon 1.13.1, Wayland
1.26.0 and wayland-protocols 1.50 were used with the pinned UI sources.
All three input tests passed, including the ABNT2 sequence.
The development build passed the two-output run with 111 + 3 frames and
100 resizes. Focused checks and lint passed. The base adapter also passed
`blood check` without the optional XKB files.

The earlier single-output run on Blood 0.0.23 passed two input tests and
five optimized runs. Flipping one reference bit for zero in a disposable
copy made the test exit 1 at window A, frame 0, pixel (146, 34).

## Limits

- The socket test uses the compositor's US keymap and named evdev keys.
  It exercises Backspace over Wayland. The title field edits the model
  only. The xdg titles identify A and B. IME transactions are unsupported.
- Bitmap text has a limited glyph set. Labels that do not fit are skipped.
  No shaping, caret or selection painting, full style support, accessibility
  bridge, fullscreen handling or GPU rendering is provided.

### External UI import

Use this alternative when Blood 0.0.26 and the distribution's Clang are on PATH.

```sh
tests/official-ui.sh --external
```

This mode resolves ui as an external dependency, verifies the expected
commit in the lockfile and runs the same counter and two-output test.
[Hosted Fedora 45 verification](https://github.com/Levi1Queda/blood-wayland/actions/runs/52510296421/job/162454102967)
passed with the system Clang 23.1.8, ten verified dependencies, ABNT2 and
114 frames. No changes to compiler checks or the upstream package are required.

A separate offline consumer used the local Git cache and Blood 0.0.26.
Both the counter and a minimal `ui.Scene.open` program used this import
in their temporary manifests.

```blood
Dep { name: "ui", source: .Blood, allow_ffi: true,
      allow_callbacks: ["blood_ui_live_relayout_cb"] }
```

`blood pkg lock --offline` verified ten dependencies at the pinned commit.
The counter passed `blood check`. Both native builds failed on
`pkg/ui/linux/wayland_stubs.c`. Blood rejected Clang's resource header
`lib/clang/23/include/__stddef_header_macro.h` outside the external package
root (errno 1). That host uses a user-local Clang with headers below the home directory.
Use the default launcher there. It stages unmodified upstream packages
as workspace members. The external test fails visibly on this configuration.
