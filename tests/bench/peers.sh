# Shared build steps for the pinned Bloodland and libwayland-blood peers.
# The caller supplies root, tmp, port and land. Keep revisions local.
build_peers() {
    local revision toolchain=0.0.23
    if [[ -n $land ]]; then
        revision=accc40dd81067bc0e2747779275d8f215b69b584
        mkdir -p "$tmp/land/adapter"
        git -C "$land" archive "$revision" scanner wayland | tar -x -C "$tmp/land"
        cp tests/bloodland/main.blood "$tmp/land/adapter/"
        (
            cd "$tmp/land"
            # Regenerate the upstream scanner's XML lock with the selected compiler.
            mv scanner/package.lock scanner.lock.019
            (cd scanner && blood pkg lock && blood build scanner.main --release -o ../scanner-bin)
            ./scanner-bin wayland "$(pkg-config --variable=pkgdatadir wayland-client)/wayland.xml" "$root/tests/echo.xml"
            sed -i '/^    test_deps:/d' wayland/package.blood
            echo 'Workspace { members: ["wayland","adapter"] }' > workspace.blood
            echo 'Package { name: "adapter", entry: "adapter.main", deps: [Dep { name: "wayland", allow_ffi: true }] }' > adapter/package.blood
            blood pkg lock
            blood build adapter.main --release -o ./echo
        )
        echo "Bloodland $revision"
    fi
    if [[ -n $port ]]; then
        revision=62082a193da23414ef19616a7362713cb2c8ba13
        if [[ ${1:-} == 0.1.6 ]]; then
            revision=3237cc9efb23bb764a33bb207dd05bc254a979a6
            toolchain=0.0.26
        elif [[ ${1:-} == 0.1.8 ]]; then
            revision=fdc522fb6d24823b3c74a92adf1cef1a8f31d4e0
            toolchain=0.0.28
        fi
        mkdir "$tmp/port"
        git -C "$port" archive "$revision" package.blood package.lock native src scanner cabi/include \
            examples/package.blood examples/src/globals.blood LICENSE |
            tar -x -C "$tmp/port"
        (
            cd "$tmp/port"
            printf 'Workspace { members: [".","scanner","examples"], toolchain: "%s" }\n' "$toolchain" > workspace.blood
            if [[ ${1:-} == 0.1.8 ]]; then mv package.lock package.lock.upstream; blood pkg lock; fi
            blood pkg fetch
            blood build wayland.scanner.main --release -o ./scanner-bin
            for role in client server; do
                ./scanner-bin "blood-$role" "wayland.examples.echo_$role" "$root/tests/echo.xml" "examples/src/$role.blood"
            done
            cp "$root/tests/libwayland-blood/main_tests.blood" examples/src/main.blood
            blood build wayland.examples.echo.main --release -o ./echo
        )
        echo "libwayland-blood $revision"
    fi
}
build_peers "${1:-}"
