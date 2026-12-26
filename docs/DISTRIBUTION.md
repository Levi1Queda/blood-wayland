# Local Git distribution

The client and server are generated Blood packages. Each package is an ordinary local Git repository so a consumer can lock an exact commit with a `.Git` dependency. The export includes generated Blood source and the runtime template; it does not bundle libwayland or protocol XML files.

## Create pinned package repositories

The exporter needs the already available `blood`, Git, `pkg-config`, and system Wayland development files used by `assemble.sh`. It installs nothing. The output directory must not already exist.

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

Git commit identity and timestamps are fixed for reproducibility. `SOURCE_DATE_EPOCH` defaults to `0`; set it to the same non-negative integer for every repeat export if a different timestamp is required. Identical source files, Blood compiler, system core XML, ordered extra XML files, and timestamp produce identical package commits. The exporter disables system and global Git configuration for repository initialization, staging, and commits.

The callback grants are derived in the distribution check from `@c_symbol` declarations in the package templates. This includes `wlserver_global_filter`, `wlserver_timer`, `wlserver_signal`, and `wlserver_fd`; keep a consumer's list in sync when the package exports change.

## Use a release

A release tag identifies the scanner, runtime templates and documentation. Export the generated packages from that checkout so consumers pin the resulting package revisions:

```sh
git clone --branch v0.1.1 https://github.com/Levi1Queda/blood-wayland.git
cd blood-wayland
scripts/export-local-git.sh /tmp/blood-wayland-packages tests/echo.xml
```

Use the revisions from `REVISIONS.txt` in the consumer manifest above. Record the release tag together with the Blood, libwayland, wayland-protocols and XML versions in the consumer notes. See [versioning](VERSIONING.md) for the 0.x policy.

## Continuous integration

[GitHub Actions](../.github/workflows/ci.yml) uses a disposable Fedora 45 container on a GitHub-hosted x86-64 runner. It verifies the Blood 0.0.23 download against a pinned SHA-256 digest and checks the Wayland library and protocol versions. The workflow runs the [development and release suites](TESTING.md), including Weston headless, interoperability with pinned bwl, and the Git distribution test. The window tests use private sockets.
