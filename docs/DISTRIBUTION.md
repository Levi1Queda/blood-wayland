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

## CI

`.github/workflows/ci.yml` runs development and uncached full release verification plus `scripts/test-distribution.sh` without accessing a desktop session. The workflow installs no packages. Its runner must already have Blood 0.0.23, Git, Bash, `pkg-config`, a C compiler, `wayland-scanner`, and the Wayland client/server and protocol development files. The tested reference environment is Fedora Linux x86-64 with libwayland 1.26.0 and wayland-protocols 1.50.

The job uses a self-hosted runner labeled `blood-wayland`. Treat that runner as trusted build infrastructure. Pull requests from forks are skipped so untrusted code cannot run on it; use an isolated, disposable runner if fork PR verification is needed. The workflow does not run the optional `--live` or `--headless` checks.

The distribution check exports the same core, echo, and xdg-shell package inputs twice, compares both full commit IDs, then creates a clean consumer pinned to those revisions and runs lock, check, lint, an optimized build and a private registry exchange. It needs no display and does not rely on `tests/multi` or its poll FFI setup. `tests/verify.sh` separately checks and builds real consumers against the generated packages.
