#!/bin/bash
# Builds a release binary and wraps it in build/MyTimer.app (ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."

# The standalone Command Line Tools may fail to link the package manifest, so
# prefer Xcode's toolchain when present. This does not change xcode-select.
XCODE_DEV="/Applications/Xcode.app/Contents/Developer"
if [[ -z "${DEVELOPER_DIR:-}" && -d "$XCODE_DEV" ]]; then
    export DEVELOPER_DIR="$XCODE_DEV"
fi

swift build -c release --product MyTimer
BIN="$(swift build -c release --show-bin-path)/MyTimer"

APP="build/MyTimer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/MyTimer"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "Built $APP"
