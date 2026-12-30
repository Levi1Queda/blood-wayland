#!/usr/bin/env bash
# Assemble the opt-in hardware tests outside the SDK and app packages.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk=${1:?expected a new workspace directory}
shift
SDK_GPU=1 scripts/sdk.sh "$sdk" gpu_window "$@"
cp -r tests/planes tests/gpu "$sdk/"
# Blood excludes *_tests.blood from executable builds.
mv "$sdk/gpu/main_tests.blood" "$sdk/gpu/main.blood"
cd "$sdk"
sed -i 's/members: \[/members: ["gpu","planes",/' workspace.blood
blood pkg lock
blood check
blood lint
