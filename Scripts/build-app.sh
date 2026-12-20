#!/bin/bash
# Builds a release binary and wraps it in build/MyTimer.app (ad-hoc signed).
#
# Optional environment variables (all unset by default, which builds exactly
# what a plain local run always has):
#   UNIVERSAL=1      build for both arm64 and x86_64 (one universal binary)
#   APP_VERSION=1.2  CFBundleShortVersionString in the bundle's Info.plist
#   APP_BUILD=42     CFBundleVersion in the bundle's Info.plist
# The version variables change only the copy inside the bundle, never
# Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")/.."

# The standalone Command Line Tools may fail to link the package manifest, so
# prefer Xcode's toolchain when present. This does not change xcode-select.
XCODE_DEV="/Applications/Xcode.app/Contents/Developer"
if [[ -z "${DEVELOPER_DIR:-}" && -d "$XCODE_DEV" ]]; then
    export DEVELOPER_DIR="$XCODE_DEV"
fi

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-}" == "1" ]]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi
# bash 3.2 (macOS /bin/bash) with set -u rejects "${ARCH_FLAGS[@]}" when the
# array is empty; this form expands to nothing instead.
swift build -c release --product MyTimer ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release --show-bin-path ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"})/MyTimer"

APP="build/MyTimer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MyTimer"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Generated from Resources/AppIcon.icon by Scripts/make-icon.sh.
cp Resources/Assets.car Resources/AppIcon.icns "$APP/Contents/Resources/"

# Stamp the version before signing: editing Info.plist afterwards would break
# the signature.
PLIST="$APP/Contents/Info.plist"
if [[ -n "${APP_VERSION:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $APP_VERSION" "$PLIST"
fi
if [[ -n "${APP_BUILD:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $APP_BUILD" "$PLIST"
fi

codesign --force --sign - "$APP"

echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/MyTimer"))"
