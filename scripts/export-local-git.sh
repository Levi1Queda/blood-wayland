#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
caller=$PWD

if (($# < 1)); then
    echo "usage: scripts/export-local-git.sh OUTPUT_DIR [PROTOCOL.xml ...]" >&2
    exit 2
fi

output=$1
shift
if [[ $output != /* ]]; then output="$caller/$output"; fi
while [[ $output != / && $output == */ ]]; do output=${output%/}; done
name=$(basename -- "$output")
if [[ -z $name || $name == . || $name == / ]]; then
    echo "output must name a new directory" >&2
    exit 2
fi
parent=$(dirname -- "$output")
mkdir -p -- "$parent"
parent=$(cd -- "$parent" && pwd -P)
output="$parent/$name"
if [[ -e $output || -L $output ]]; then
    echo "output already exists: $output" >&2
    exit 1
fi

inputs=()
for file in "$@"; do
    if [[ $file != /* ]]; then file="$caller/$file"; fi
    if [[ ! -f $file ]]; then
        echo "protocol XML not found: $file" >&2
        exit 1
    fi
    inputs+=("$file")
done

for command in blood git pkg-config; do
    if ! command -v "$command" >/dev/null 2>&1; then
        echo "required preinstalled command not found: $command" >&2
        exit 1
    fi
done

epoch=${SOURCE_DATE_EPOCH:-0}
if [[ ! $epoch =~ ^[0-9]+$ ]]; then
    echo "SOURCE_DATE_EPOCH must be a non-negative integer" >&2
    exit 2
fi

staging=$(mktemp -d "$parent/.${name}.XXXXXX")
cleanup() {
    if [[ -n ${staging:-} && -d $staging ]]; then rm -rf -- "$staging"; fi
}
trap cleanup EXIT

(
    cd -- "$root/scan"
    blood build scan.main --release -o "$staging/.wl-scan"
)
WL_SCAN="$staging/.wl-scan" "$root/assemble.sh" "$staging/wlgen" "${inputs[@]}"
WL_SCAN="$staging/.wl-scan" "$root/assemble.sh" --server "$staging/wlserver" "${inputs[@]}"
rm -- "$staging/.wl-scan"

commit_package() {
    local package=$1
    local repo="$staging/$package"
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" init -q
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$repo" add -- .
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        GIT_AUTHOR_NAME='Blood Wayland' \
        GIT_AUTHOR_EMAIL='blood-wayland@example.invalid' \
        GIT_COMMITTER_NAME='Blood Wayland' \
        GIT_COMMITTER_EMAIL='blood-wayland@example.invalid' \
        GIT_AUTHOR_DATE="@$epoch +0000" \
        GIT_COMMITTER_DATE="@$epoch +0000" \
        git -C "$repo" commit -q -m "Generate $package package sources"
    git -C "$repo" rev-parse HEAD
}

wlgen_rev=$(commit_package wlgen)
wlserver_rev=$(commit_package wlserver)
{
    printf 'wlgen %s\n' "$wlgen_rev"
    printf 'wlserver %s\n' "$wlserver_rev"
} > "$staging/REVISIONS.txt"

mv -Tn -- "$staging" "$output"
# Some versions of mv exit successfully when --no-clobber skips a move.
if [[ -d $staging ]]; then
    echo "output already exists: $output" >&2
    exit 1
fi
staging=
trap - EXIT
printf 'Local Git packages created at %s\n' "$output"
cat "$output/REVISIONS.txt"
