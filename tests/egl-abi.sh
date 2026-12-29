#!/usr/bin/env bash
# Compare a single system-linked C consumer with and without the experimental
# ABI. Never install anything or change the caller's library search path.
set -euo pipefail
unset BLOOD_DB LD_LIBRARY_PATH LD_PRELOAD WAYLAND_DISPLAY WAYLAND_SOCKET DISPLAY
export LC_ALL=C
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir "$tmp/egl" "$tmp/lib"
cp tests/abi/egl/*.blood "$tmp/egl/"
echo 'Workspace { members: ["egl"] }' > "$tmp/workspace.blood"
(
    cd "$tmp"
    blood pkg lock
    blood test --release
    # Blood excludes test batches from static libraries. Build the identical
    # fixture as a library only in this temporary workspace for the C peer.
    mv egl/window_tests.blood egl/window.blood
    blood check
    blood lint
    blood build wleglabi --release --emit staticlib -o ./window.a
    echo '{ global: wl_egl_window_*; local: *; };' >exports.map
    cc -shared -Wl,-soname,libwayland-egl.so.1 -Wl,--version-script=exports.map \
        -Wl,--no-undefined -Wl,--whole-archive window.a -Wl,--no-whole-archive \
        -o lib/libwayland-egl.so.1 -lpthread -lm -ldl
)
soname=libwayland-egl.so.1
cc -std=c11 -Wall -Wextra -Werror tests/abi/egl.c -o "$tmp/consumer" $(pkg-config --cflags --libs wayland-egl)
ldd "$tmp/consumer" | grep -F "$soname"
LD_LIBRARY_PATH="$tmp/lib" ldd "$tmp/consumer" | grep -F "$tmp/lib/$soname"
symbols() {
    nm -D --defined-only "$1" | awk '$2 == "T" && $3 ~ /^wl_/ {print $3}' | sort
}
symbols "$(pkg-config --variable=libdir wayland-egl)/$soname" > "$tmp/expected"
symbols "$tmp/lib/$soname" > "$tmp/actual"
test "$(wc -l <"$tmp/actual")" -eq 4
diff -u "$tmp/expected" "$tmp/actual"
timeout 10 "$tmp/consumer" > "$tmp/reference"
LD_LIBRARY_PATH="$tmp/lib" timeout 10 "$tmp/consumer" > "$tmp/output"
diff -u "$tmp/reference" "$tmp/output"
cat "$tmp/output"
echo 'wayland-egl: 4 exports and driver callbacks matched'
