# Versioning and compatibility

blood-wayland is a developer preview during the Blood 0.x series. The SDK stays on 0.x releases until Blood reaches 1.0 and the public API completes a stability review.

## Releases

- Tags are named `v0.x.y`. The current line is `v0.1.0`.
- A new `0.x` minor release may change generated names, public functions, error cases or the supported Blood revision. Read the release notes before updating a consumer.
- A patch release (`0.x.y+1`) contains fixes and compatible documentation or performance changes.
- Every release updates the package manifests, [CHANGELOG](../CHANGELOG.md) and the compatibility table in [TESTING](TESTING.md).

## Pinning

Depend on an exact revision, never on the moving branch. Resolve the release tag to its commit with `git rev-parse v0.1.0` and pin that ID, as described in [distribution](DISTRIBUTION.md):

```blood
Dep {
    name: "wlgen",
    source: .Git {
        url: "file:///path/to/blood-wayland/wlgen",
        rev: "<revision from the release tag>"
    },
    allow_ffi: true,
    allow_callbacks: ["wlgen_dispatch"]
}
```

Generated packages are produced from protocol XML by `assemble.sh` and `scripts/export-local-git.sh`. A release tag identifies the scanner, runtime templates and documentation; it does not bundle protocol XML files or libwayland. Record the Blood, libwayland, wayland-protocols and XML revisions alongside the SDK tag when reproducing a build.

## Compatibility

The tested baseline is Linux x86-64 little-endian with the Blood and libwayland versions listed in [TESTING](TESTING.md). Newer official Blood releases are tested in a separate CI job before the pinned compiler is updated. Unsupported platforms and compositors are not covered by a compatibility claim until tested.

## Before 1.0

A 1.0 tag requires Blood 1.0 and an API freeze review covering public names, error cases, ownership rules and deprecation policy. Features outside the SDK scope (compositor policy, desktop integration, GPU import and rendering) do not block 1.0.
