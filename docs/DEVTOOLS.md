# Blood Wayland developer tools

The SDK checkout includes a local [bwl command](../bwl). It uses Bash and
the Python 3 standard library to run the Blood [scanner](SCANNER.md), the
[SDK assembler](../scripts/sdk.sh) and a [Blood registry probe](../tools/probe/main.blood).
Run the commands below from the checkout. Use `-C DIR` before a command to
change the working directory, including the base for XML paths.

```sh
./bwl version
./bwl doctor --json
./bwl init my-app --template app
./bwl -C my-app generate
./bwl -C my-app build --locked
./bwl -C my-app test --locked --headless --json
./my-app/build/app
```

The last command opens a window. Generation, validation, builds and tests
can run without a display. `doctor --json` checks Blood, Clang, pkg-config,
Wayland libraries and SDK XML availability without connecting to a session.
Add `--live` to check advertised versions and the integer or fractional scale path. This connects to the selected display and reports missing prerequisites for an xdg window. Use Blood 0.0.28 and the [Linux SDK requirements](../README.md). The CLI
does not install tools. Set `WL_SCAN` to the absolute path of a matching
scanner to skip compiling it. `WAYLAND_XML` overrides the core XML path.
The default binary cache is `$XDG_CACHE_HOME/blood-wayland` or
`~/.cache/blood-wayland`. Set `BWL_CACHE` to use another trusted directory.

## Start a project

`init` creates a new directory and refuses to overwrite an existing one.
Choose a template with `-t` or `--template`.

- `app` is the default. It opens the small [hello window](../examples/hello/)
  and adds an `AGENTS.md` with the matching SDK's build and verification commands.
- `client` lists globals using the [registry client](../examples/inspect/).
- `server` runs an [echo server](../examples/echo-server/) with its local
  copy of the custom echo XML.
- `window` uses the [low-level SHM window](../examples/window/).
- `panel` requests a [layer-shell panel](../examples/panel/) with xdg fallback.
- `compositor` builds [Blood Desktop](../examples/desktop/).
  Its executable accepts `--help`, `--headless` and `--nested`.

Edit `app/*.blood`, including `app/package.blood`. Each build assembles
a fresh temporary SDK workspace with the edited app and extra XML. It
publishes `build/app` after success. Use `build --release` for an optimized
build. `test` checks and runs tests in that workspace, including SDK package
tests. At the SDK root, `./bwl test` runs the scanner tests.

## Diagnose an existing executable

Run `./bwl diagnose --headless -- ./my-app` with headless Cage, or
`./bwl diagnose -- ./my-app` on the selected Wayland display. Use a
disposable client. The command stops the process after probing its first
XDG/SHM window. Add `--json` before `--` for CI. The standalone Python
probe works without Blood. See [the GNOME Calculator case](DIAGNOSE.md)
for the observed failure, reproduction and limitations.

## Verify your first window

Run `./bwl -C my-app test --locked --headless --json` on an `app` project.
The check runs the Blood tests and builds the edited app in a temporary
workspace. It launches that executable and the SDK's software compositor
on a private socket pair with an eight-second runtime deadline. It needs
the usual SDK development tools and works without a desktop or GPU.

The compositor samples the first mapped XDG toplevel at integer scale.
It verifies keyboard focus and `wl_buffer.release` for the first SHM
buffer, sends `xdg_toplevel.close`, and checks surface release and clean
exit. The template's 320 × 180 window checks two colors configured in
`bwl.json`.

```json
"headless": {
  "pixels": [
    {"x": 0, "y": 0, "rgb": "#140f14"},
    {"x": 160, "y": 90, "rgb": "#ff3045"}
  ]
}
```

Coordinates start at the top left of the window. Set one to sixteen
distinct points. When editing a color in `app/main.blood`, update its
expectation here. Older `app` projects can add the same `headless` field
with their own colors. Only protocol generation inputs affect `bwl.lock`.

The JSON result has `format`, `ok` and `stage`. It includes `checks` and
exit codes after launch, and `frame` contains measured and expected RGB
values when the compositor saw a frame. An out-of-bounds sample has
`actual: null`. Failures include a `message` and exit nonzero. Use
`doctor --json` for missing prerequisites, `generate` for a deliberate
lock update, and [troubleshooting](TROUBLESHOOTING.md) for an absent frame.

For a reproducible missing ACK, run `python3 tests/first_window.py` from
the SDK checkout. The [first-window pilot](FIRST-WINDOW.md) compares
the same instrumented XDG/SHM client here and on headless Weston.

## SDK protocol lists

For template projects, the lock includes the distinct XMLs from both
[client.list](../protocols/client.list), [server.list](../protocols/server.list)
and the [bundled wlr protocols](../protocols/README.md).
Run generate and review the updated lock after upgrading the SDK. The
standalone security broker is assembled separately through the
[opt-in workflow](EXTENSIONS.md).

## Choose protocols

```sh
./bwl protocols
./bwl protocols --json tests/echo.xml
./bwl protocols --interface demo_child_v1 tests/echo.xml
./bwl validate core xdg-shell
./bwl -C my-app add viewporter ../tests/echo.xml
./bwl -C my-app generate
./bwl -C my-app validate --locked
./bwl -C my-app remove viewporter
./bwl -C my-app build
```

With no input, `protocols` lists the installed XML filenames by stem,
the bundled wlr protocols, `core` and any custom paths configured
in the current project. With inputs, it describes declarations. Use
`--json` for documentation and argument details. See [scanner validation
and comparison](SCANNER.md) for external references and breaking changes.

`add` and `remove` validate the resulting package before replacing
`bwl.json`. Include dependent protocols in the same invocation. Custom
XML is referenced by relative path. Keep it inside the project if you plan
to move the project. Removing a path leaves the original XML untouched.

### Generate without an app

A scanner-only directory can contain a `bwl.json` like this one and its
own `custom.xml`, for example a copy of [echo.xml](../tests/echo.xml).

```json
{
  "format": 1,
  "protocols": ["custom.xml"],
  "interfaces": ["demo_child_v1"]
}
```

Without a `template`, local XML generation and locking require no
Wayland installation. App manifests include their template and `core`.
An omitted or empty `interfaces` list selects all interfaces. Otherwise
selection follows object and enum references. You can override it for a
single generation with repeated `--interface NAME` flags.

```sh
./bwl -C my-app generate --client
./bwl -C my-app generate --server --locked
./bwl generate --raw tests/echo.xml -o echo-raw
./bwl generate --client --interface demo_child_v1 tests/echo.xml -o echo-client
```

By default, generated source goes to `generated/client`, `generated/server`
or `generated/raw`. Specify a new or empty directory for `--out`.
Typed output contains the bindings and catalog. Use the assembler for the
runtime. The standalone snapshot can be smaller than a working app's
bindings. App builds always include the SDK defaults and complete project
XML so the runtime can use its required interfaces.

### Locking and incremental output

The first successful project generation, build or test writes `bwl.lock`.
Keep it with `bwl.json` and the XML. It records the SDK version, scanner
source hash, configured selection, ordered XML paths or protocol names and
SHA-256 hashes. App locks also cover implicit SDK protocols. There are no
timestamps or absolute installation paths in the lock. It covers generation
inputs, not compiler binaries, system libraries or app code.

Pass `--locked` to `generate`, `validate`, `build` or `test` to fail on
missing or changed inputs before publishing output. After an intentional
change, run `generate` and review the new lock. Explicit XML operands on
`generate` or `validate` bypass the project and its lock.

`generate` keeps a local `.bwl-cache.json` per output directory. Each file
is keyed by scanner binary, mode, selected interfaces and XML contents.
The catalog depends on the whole set. Cache hits verify output hashes and
leave timestamps untouched. A changed XML regenerates its bindings and
rechecks the catalog. Save manual edits outside generated directories.
A changed managed output may be regenerated. Stale files are removed only
if they still match their previous hashes.

## Inspect a display

```sh
./bwl inspect
./bwl inspect --json --interface wl_output
./bwl inspect --json --interface wl_seat
./bwl trace --duration 250 --limit 256 --json
./bwl trace --direction event --interface wl_output --message mode
```

Both commands connect to the selected Wayland display. `inspect` lists
advertised registry IDs, names and versions, then binds outputs and seats
and reports their negotiated versions. Output details include geometry,
physical size in millimeters, make and model, name, transform, scale, and
modes with refresh in millihertz. Seat details include name, capability
bits, pointer, keyboard and touch. Older globals may omit some fields.
Missing strings are empty, missing dimensions are zero and default scale
is one. Inspection can expose device identifiers. Review it before sharing.

`trace` records only the probe's own real connection. It binds outputs
and seats and creates and destroys an unmapped surface when a compositor
is available. It never subscribes to keyboard or pointer input. Internal
registry traffic and other applications are outside its scope. To trace
your app's own messages, enable its [runtime trace](BINDINGS.md#message-tracing).

The default captures the initial exchange. `--duration MS` adds up to
60,000 ms. The buffer retains the last 1–65,536 records, default 1,024.
`--direction request|event`, `--interface`, `--message`, `--object` and
`--opcode` combine as exact matches after collection. JSON contains
`entries` and the pre-filter overwrite count `dropped`. Entries report
monotonic `time_ns`, direction, interface, message, object ID, version,
opcode, wire bytes and descriptor count. The CLI clears `WAYLAND_DEBUG`
and suppresses probe stderr. Trace output excludes argument payloads,
device names and descriptor numbers.

### Graphical inspector

```sh
scripts/sdk.sh inspector-work inspector
(cd inspector-work && blood build inspector.main -o ./registry)
./inspector-work/registry
```

[Protocol Inspector](../examples/inspector/) refreshes the registry every
second. Use the wheel, arrow keys, Page Up/Down or Home/End to scroll.
Tab cycles through all, core (`wl_`) and extension names. Escape exits.
The bitmap font displays uppercase labels. Use `bwl inspect --json` for
the exact original names. `--once` exits after the first frame callback.
`--capture` prints the count at that point and waits for stdin before
closing.

![Protocol Inspector displaying the live registry on headless Cage](../examples/inspector/preview.png)

## Check the tools

```sh
./bwl benchmark --runs 5 core tests/echo.xml
tests/devtools.sh
tests/devtools.sh --headless --templates
```

The benchmark reports generation bytes, elapsed nanoseconds per complete
client-generation pass and the median. Each pass includes process startup.
It excludes compiler startup and measures no client/server roundtrips.

On Linux x86-64 with Blood 0.0.23 the focused tests built all six templates,
verified cache reuse and invalidation, regenerated a relocated custom
manifest byte-for-byte, and exercised both inspector frame modes under
private headless Cage. That display provided 24 globals, one output, one
seat and 10 trace records. Counts vary by compositor. The tests check
redaction, filters and bounded history. They do not establish interactive
input behavior on every compositor.
