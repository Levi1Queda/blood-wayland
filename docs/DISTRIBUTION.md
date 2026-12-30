# Local Git distribution

The client and server are generated Blood packages. Each package is an ordinary local Git repository so a consumer can lock an exact commit with a `.Git` dependency. The export includes generated Blood source and the runtime template; it does not bundle libwayland or protocol XML files.

## Start from a working app

```sh
./scripts/export-local-git.sh --example ./my-wayland tests/echo.xml
./my-wayland/app/run.sh
```

The first command generates both Git repositories and a starter in `app/`. Its `package.blood` contains the exact package commits, local URLs and callback grants. The runner locks those dependencies, opens a private display, binds the compositor and verifies surface creation and destruction. Expect `Created and destroyed a Wayland surface`.

Choose a new path containing letters, digits, slashes, dots, underscores or hyphens. Blood 0.0.23 restricts local Git URLs. Update both absolute URLs if you move the repositories. Edit [the starter](../examples/consumer/main.blood) in your copy or copy the relevant `Dep` blocks into an existing app.

## Create pinned package repositories

The exporter uses Blood, Clang, Git, `pkg-config`, and the Wayland development files used by `assemble.sh`. Choose a new output directory.

From the project root, pass any extra protocol XML files after the output directory. The system core XML is included automatically in both packages.

```sh
scripts/export-local-git.sh /tmp/blood-wayland-packages tests/echo.xml \
  "$(pkg-config --variable=pkgdatadir wayland-protocols)/stable/xdg-shell/xdg-shell.xml"
```

The command builds `wl-scan` from `scan/`, assembles `wlgen` and `wlserver`, and creates one Git repository for each package. It prints their full commit IDs and writes the same IDs to `REVISIONS.txt`. The output path is new and the completed directory appears only after both package commits have been created.

Use those exact IDs in a consumer manifest. Keep the URL as a local `file://` URL and copy all callback names declared by each package's `@c_symbol` declarations into `allow_callbacks`.

```blood
Package {
    name: "my_app"
    entry: "my_app.main"
    deps: [
        Dep {
            name: "wlgen",
            source: .Git {
                url: "file:///tmp/blood-wayland-packages/wlgen",
                rev: "<wlgen revision from REVISIONS.txt>"
            },
            allow_ffi: true,
            allow_callbacks: ["wlgen_dispatch"]
        }
        Dep {
            name: "wlserver",
            source: .Git {
                url: "file:///tmp/blood-wayland-packages/wlserver",
                rev: "<wlserver revision from REVISIONS.txt>"
            },
            allow_ffi: true,
            allow_callbacks: [
                "wlserver_bind", "wlserver_connect", "wlserver_disconnect",
                "wlserver_fd", "wlserver_global_filter", "wlserver_release",
                "wlserver_request", "wlserver_signal", "wlserver_timer"
            ]
        }
    ]
}
```

Run the normal consumer commands from that application's directory:

```sh
blood pkg lock
blood check
blood lint
blood build my_app.main --release
```

The local Git revisions pin the generated package source. They do not pin the host libwayland or extra XML inputs; record the Blood, libwayland, wayland-protocols, and XML versions alongside the revisions when sharing a reproduction. Use the same ordered XML inputs when exporting again.

Git commit identity and timestamps are fixed for reproducibility. `SOURCE_DATE_EPOCH` defaults to `0`. Use the same non-negative value for every export if you need a different timestamp. Identical source files, Blood compiler, system core XML, ordered extra XML files, and timestamp produce identical package commits. Exports use Git's SHA-1 object format for compatibility with Blood 0.0.23. If you export from `v0.1.1` with a SHA-256 Git default, run the exporter with `GIT_DEFAULT_HASH=sha1`.

The exporter derives callback grants from the generated `@c_symbol` declarations. The distribution check builds the generated manifest against both repositories.

## Use a release

Build the scanner and templates from the same tag. These commands reproduce 0.1.8.

```sh
git clone --branch v0.1.8 https://github.com/Levi1Queda/blood-wayland.git
cd blood-wayland
scripts/export-local-git.sh /tmp/blood-wayland-packages tests/echo.xml
```

Use the revisions from `REVISIONS.txt` in the consumer manifest above. Record the release tag together with the Blood, libwayland, wayland-protocols and XML versions in the consumer notes. See [versioning](VERSIONING.md) for the 0.x policy.

## Continuous integration

[GitHub Actions](../.github/workflows/ci.yml) uses a disposable Fedora 45 container on a GitHub-hosted x86-64 runner. It verifies the Blood 0.0.23, 0.0.25, 0.0.26 and 0.0.28 downloads against pinned SHA-256 digests and checks the Wayland library and protocol versions. The workflow runs the [development and release suites](TESTING.md), including Weston headless, interoperability with pinned bwl, and the Git distribution test. The window tests use private sockets.

## Optional local workspace

The Git exporter retains the existing two-package layout. Use
`scripts/sdk.sh NEW_DIR hello desktop` for an editable multi-package
workspace. `--client-only` omits the server and compositor.
`--server-only` omits the client and application layers. Copy the
appropriate example manifests when adding a program. For standalone
wlrender use the top-level Blood files from render/, excluding its
optional subdirectories. For the XKB, native transport or GPU options
see [applications](APPS.md), [native](NATIVE.md) and [GPU](EGL.md).

The [bwl manifest](DEVTOOLS.md) records XML choices and hashes separately
from Blood package.lock. A reproducible application build also needs the
same SDK sources, compiler, system libraries, headers and XML files.
