#!/bin/bash
set -euo pipefail

APP_NAME="${APP_NAME:-DingdingWalk}"
EXECUTABLE="${1:-build/$APP_NAME.app/Contents/MacOS/$APP_NAME}"

if [ ! -f "$EXECUTABLE" ]; then
    echo "FAIL: built executable not found at $EXECUTABLE" >&2
    exit 1
fi

arch_info="$(lipo -info "$EXECUTABLE" 2>/dev/null || true)"

for arch in arm64 x86_64; do
    if [[ "$arch_info" != *"$arch"* ]]; then
        echo "FAIL: expected $EXECUTABLE to include $arch slice" >&2
        echo "      $arch_info" >&2
        exit 1
    fi
done

echo "BuildUniversalBinaryTests passed"
