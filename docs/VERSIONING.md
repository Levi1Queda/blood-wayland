# Versioning and compatibility

blood-wayland is a developer preview during the Blood 0.x series. The SDK stays on 0.x releases until Blood reaches 1.0 and the public API completes a stability review.

## Releases

- Tags are named `v0.x.y`. Build the scanner and runtime templates from the same tag. [GitHub Releases](https://github.com/Levi1Queda/blood-wayland/releases)
- A new `0.x` minor release may change generated names, public functions, error cases or the supported Blood revision. Read the release notes before updating a consumer.
- A patch release (`0.x.y+1`) contains fixes, compatible additions, documentation or performance changes. Optional experimental packages have their own stability limits.
- Every release updates the package manifests, [CHANGELOG](../CHANGELOG.md) and the compatibility table in [TESTING](TESTING.md).

## Pinning

Clone the SDK tag and [export the generated packages](DISTRIBUTION.md#use-a-release). Pin each dependency to its package commit from `REVISIONS.txt`:

```blood
Dep {
    name: "wlgen",
    source: .Git {
        url: "file:///tmp/blood-wayland-packages/wlgen",
        rev: "<wlgen revision from REVISIONS.txt>"
    },
    allow_ffi: true,
    allow_callbacks: ["wlgen_dispatch"]
}
```

The SDK tag identifies the scanner, runtime templates and documentation. Use `git rev-parse 'v0.1.5^{commit}'` in the SDK checkout to record its commit. Also record the Blood, libwayland, wayland-protocols and XML revisions when reproducing a build.

## Compatibility

The tested baseline is Linux x86-64 little-endian with the Blood and libwayland versions listed in [TESTING](TESTING.md). Validate each newer compiler in a separate checkout before updating the pin.

## Before 1.0

A 1.0 tag requires Blood 1.0 and an API freeze review covering public names, error cases, ownership rules and deprecation policy. The default bindings remain the compatibility baseline. Experimental compositor, native transport and GPU APIs require independent stability reviews.
