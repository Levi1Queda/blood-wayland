#!/usr/bin/env bash
# Run the same binaries against the system and the pinned port in isolation.
set -euo pipefail
export LC_ALL=C
unset LD_LIBRARY_PATH
tmp=$1
checkout=$2
dir=$tmp/abi
mkdir "$dir"
revision=62082a193da23414ef19616a7362713cb2c8ba13
if [[ ${3:-} == 0.1.6 ]]; then revision=3237cc9efb23bb764a33bb207dd05bc254a979a6; fi
if [[ ${3:-} == 0.1.8 ]]; then revision=fdc522fb6d24823b3c74a92adf1cef1a8f31d4e0; fi
git -C "$checkout" archive "$revision" | tar -x -C "$dir"
(
    cd "$dir"
    sed -i 's/common: Link { c_sources/common: Link { c_flags: ["-fPIC"], c_sources/' package.blood cabi/package.blood
    if [[ ${3:-} == 0.1.8 ]]; then
        sed -i 's/toolchain: "0.0.27"/toolchain: "0.0.28"/' workspace.blood
        mv package.lock package.lock.upstream
        blood pkg lock
    fi
    blood pkg fetch
    # Build just the two libraries, with the upstream linker scripts. No
    # system install, headers, scanner build or extra build tools needed.
    mkdir -p build/lib
    blood build wayland.cabi --emit staticlib -o build/libwayland.a
    cc -O2 -fPIC -Wall -Wextra -c cabi/native/trap.c -o build/trap.o
    objects=()
    fallback=(build/trap.o)
    if [[ -f cabi/native/entries.S ]]; then
        # The new port uses upstream assembly entry points before the archive.
        cc -c cabi/native/entries.S -o build/entries.o
        objects=(-Wl,-z,muldefs build/trap.o build/entries.o)
        fallback=()
    fi
    for role in client server; do
        soname=libwayland-$role.so.0
        cc -shared -o "build/lib/$soname" -Wl,-soname,"$soname" \
            -Wl,--version-script="cabi/$role.map" -Wl,--no-undefined-version -Wl,--no-undefined \
            -Wl,--gc-sections "${objects[@]}" -Wl,--whole-archive build/libwayland.a -Wl,--no-whole-archive \
            "${fallback[@]}" -lpthread -lm -ldl
    done
)
lib=$dir/build/lib
for role in client server; do
    LD_LIBRARY_PATH="$lib" ldd "$tmp/$role" | grep -F "$lib/libwayland-$role.so.0"
    awk -F'"' '/= "wl_/ {print $2}' "$role/native.blood" | sort -u > "$dir/imports"
    nm -D --defined-only "$lib/libwayland-$role.so.0" | awk '$2=="T" {print $3}' | sort -u > "$dir/exports"
    comm -23 "$dir/imports" "$dir/exports" > "$dir/missing"
    if [[ -s $dir/missing ]]; then cat "$dir/missing" >&2; exit 1; fi
    printf '#!/usr/bin/env bash\nLD_LIBRARY_PATH=%q exec %q\n' "$lib" "$tmp/$role" > "$tmp/$role-port"
    chmod +x "$tmp/$role-port"
done
for server in server server-port; do
    for client in client client-port; do
        timeout -k 2 15 tests/blood-pair.sh "$tmp/$server" "$tmp/$client" | tee "$dir/results"
        grep -qx 'Blood compositor: 640x360, SHM pixels and close verified' "$dir/results"
        grep -qx 'buffers released, window closed' "$dir/results"
    done
done
timeout -k 2 15 tests/blood-pair.sh "$tmp/bwl-compositor" "$tmp/client-port"
timeout -k 2 15 tests/blood-pair.sh "$tmp/server-port" "$tmp/bwl-client"
echo 'ABI: six window pairings passed'
