#!/usr/bin/env bash
# Run the two-window example on a private software compositor.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# != 2 || $1 != --headless || $2 != --verify ]]; then
    echo "usage: [BLOOD_UI_SOURCE=checkout] $0 --headless --verify" >&2
    exit 2
fi
revision=5e39bf1df33b6f948a10ad29dc8060682bf0233d
if [[ -n ${BLOOD_UI_SOURCE:-} ]]; then
    src=$BLOOD_UI_SOURCE
else
    src=$(mktemp -d)
    trap 'rm -rf -- "$src"' EXIT
    git init -q --object-format=sha1 "$src"
    git -C "$src" fetch -q --no-tags --depth=1 https://github.com/anomalyco/blood.git "$revision"
fi
tests/official-ui.sh "$src"
