#!/usr/bin/env bash
# Standalone experiment. The private library is visible only to its consumer.
set -euo pipefail
unset BLOOD_DB LD_LIBRARY_PATH LD_PRELOAD LD_AUDIT WAYLAND_DISPLAY WAYLAND_SOCKET WAYLAND_DEBUG
export LC_ALL=C
cd "$(dirname "$0")/.."
cycles=${1:-100}
if (( $# > 1 )) || [[ ! $cycles =~ ^[1-9][0-9]*$ ]]; then
    echo 'usage: tests/client-abi.sh [cycles]' >&2
    exit 2
fi
pkg-config --print-errors --exists 'wayland-client = 1.26.0'
soname=libwayland-client.so.0
reference="$(pkg-config --variable=libdir wayland-client)/$soname"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tmp=$(cd "$tmp" && pwd -P)
mkdir "$tmp/client" "$tmp/lib"
cp abi/client/*.blood abi/client/*.S "$tmp/client/"
cp tests/abi/client/roundtrip_tests.blood "$tmp/client/roundtrip.blood"
(
    cd "$tmp"
    echo 'Workspace { members: ["client"] }' > workspace.blood
    blood --version
    blood pkg lock
    blood test wlclientabi
    blood check
    blood lint
    blood build wlclientabi --release --emit staticlib -o ./client.a
    echo '{ global: wl_*; local: *; };' > exports.map
    cc -shared -Wl,-soname,"$soname" -Wl,--version-script=exports.map -Wl,--no-undefined \
        client/interfaces.S client/marshal.S -Wl,--whole-archive client.a -Wl,--no-whole-archive \
        -o "lib/$soname" -lpthread -lm -ldl
)
# PIC avoids copy relocations for the wl_interface objects.
cc -std=c11 -Wall -Wextra -Werror -fPIC -pie -Wl,-z,now tests/abi/client/consumer.c \
    -o "$tmp/consumer" $(pkg-config --cflags --libs wayland-client) -ldl
python3 scripts/abi-inventory.py --client-only --check --summary \
    --client-so "$tmp/lib/$soname" --consumer "$tmp/consumer"
timeout -k 2 30 python3 -u tests/abi/client/compare.py \
    "$tmp/consumer" "$reference" "$tmp/lib/$soname" "$cycles"

if [[ ${ABI_WESTON:-0} == 1 ]]; then
    cc -std=c11 -Wall -Wextra -Werror -fPIC -pie tests/abi/client/weston.c -o "$tmp/weston-client" \
        $(pkg-config --cflags --libs wayland-client) -ldl
    tests/weston.sh "$tmp/weston-client" "$reference" "$tmp/lib/$soname"
fi
