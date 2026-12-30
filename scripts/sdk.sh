#!/usr/bin/env bash
# Build a fresh local workspace without modifying the SDK or the consumer.
set -euo pipefail
unset BLOOD_DB
side=both
case ${1:-} in
    --client-only) side=client; shift ;;
    --server-only) side=server; shift ;;
esac
if (( $# < 1 )); then echo 'usage: scripts/sdk.sh [--client-only|--server-only] NEW_DIR [example ...]' >&2; exit 2; fi
root=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
out=$1
shift
mkdir -- "$out"
out=$(cd -- "$out" && pwd -P)
trap 'rm -rf -- "$out"' EXIT
if [[ -z ${WL_SCAN:-} ]]; then
    (cd "$root/scan" && blood build scan.main --release -o "$out/wl-scan")
    export WL_SCAN="$out/wl-scan"
fi
base=$(pkg-config --variable=pkgdatadir wayland-protocols)
members=
member() {
    if [[ -n $members ]]; then members+=,; fi
    members+='"'$1'"'
}
assemble_side() {
    local lib=$1 name path old
    shift
    local xml=() list=server
    if [[ $lib == wlgen ]]; then list=client; fi
    while IFS= read -r name; do xml+=("$base/$name"); done <"$root/protocols/$list.list"
    xml+=("$root"/protocols/wlr-*.xml)
    if [[ $gpu == 1 || ( $lib == wlgen && $gpu_window == 1 ) ]]; then
        xml+=("$base/stable/linux-dmabuf/linux-dmabuf-v1.xml"
            "$base/unstable/linux-explicit-synchronization/linux-explicit-synchronization-unstable-v1.xml")
    fi
    if [[ $gpu == 1 ]]; then xml+=("$base/staging/linux-drm-syncobj/linux-drm-syncobj-v1.xml"); fi
    while IFS= read -r path; do
        [[ -n $path ]] || continue
        for old in "${xml[@]}"; do [[ $old != "$path" ]] || continue 2; done
        xml+=("$path")
    done <<<"${SDK_EXTRA_XML:-}"
    "$root/assemble.sh" "$@" "$out/$lib" "${xml[@]}"
    member "$lib"
}
copy_package() {
    local path=$1 dest=$2
    mkdir -- "$out/$dest"
    cp -- "$path/"*.blood "$out/$dest/"
    cp "$root/LICENSE" "$out/$dest/"
    member "$dest"
}
gpu=${SDK_GPU:-0}
gpu_window=0
for example in "$@"; do
    if [[ $example == gpu_window ]]; then gpu_window=1; fi
done
if [[ $side != server ]]; then
    native_window=${SDK_NATIVE_WINDOW:-0}
    case $native_window in
        0|1)
            assemble_side wlgen
            for component in render input window; do copy_package "$root/$component" "wl$component"; done
            if [[ $gpu == 1 || $gpu_window == 1 ]]; then
                copy_package "$root/render/egl" wlegl
                copy_package "$root/render/dmabuf" wldmabuf
            fi
            if [[ $gpu == 1 ]]; then copy_package "$root/render/syncobj" wlsync; fi
            if [[ $native_window == 1 ]]; then
                sed -i '/deps: \[/a\        Dep { name: "wlnative", allow_ffi: true }' "$out/wlwindow/package.blood"
            fi
            ;;
        only)
            copy_package "$root/render" wlrender
            copy_package "$root/window/native" wlwindow
            cp "$root/window/size.blood" "$out/wlwindow/"
            ;;
        *) echo 'SDK_NATIVE_WINDOW expects 0, 1 or only' >&2; exit 2 ;;
    esac
    if [[ $native_window != 0 ]]; then
        "$root/assemble.sh" --native "$out/wlnative" "$base/stable/xdg-shell/xdg-shell.xml" \
            "$base/stable/viewporter/viewporter.xml" "$base/staging/fractional-scale/fractional-scale-v1.xml"
        member wlnative
        if [[ $native_window == 1 ]]; then cp "$root/window/native/window.blood" "$out/wlwindow/native.blood"; fi
    fi
fi
if [[ $side != client ]]; then
    # Security contexts are opt-in and never published automatically.
    if [[ ${SDK_SECURITY_CONTEXT:-0} == 1 ]]; then
        SDK_EXTRA_XML="${SDK_EXTRA_XML:-}"$'\n'"$base/staging/security-context/security-context-v1.xml"
        copy_package "$root/extensions" wlext
    fi
    assemble_side wlserver --server
    copy_package "$root/compositor" wlcompositor
fi
for example in "$@"; do
    [[ $example =~ ^[a-zA-Z][a-zA-Z0-9_-]*$ ]] || { echo 'Invalid example name' >&2; exit 2; }
    case $example in
        notes) copy_package "$root/input/xkb" wlxkb ;;
        cube)
            if [[ ! -d $out/wlegl ]]; then copy_package "$root/render/egl" wlegl; fi
            ;;
    esac
    copy_package "${SDK_EXAMPLE_DIR:-$root/examples}/$example" "$example"
done
printf 'Workspace { members: [%s] }\n' "$members" >"$out/workspace.blood"
(cd -- "$out" && blood pkg lock)
trap - EXIT
