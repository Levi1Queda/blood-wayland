#!/usr/bin/env bash
# Build a two-package workspace away from the source tree.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
./assemble.sh "$tmp/wlgen"
cp -r examples/inspect "$tmp/inspect"
cd "$tmp"
unset BLOOD_DB
echo 'Workspace { members: ["wlgen", "inspect"] }' >workspace.blood
blood pkg lock >&2
blood build inspect.main -o "$tmp/list" >&2
"$tmp/list"
