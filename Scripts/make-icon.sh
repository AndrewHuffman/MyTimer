#!/bin/bash
# Compiles Resources/AppIcon.icon into Resources/Assets.car and
# Resources/AppIcon.icns.
#
# AppIcon.icon is the icon's source, in Icon Composer's format: icon.json plus
# SVG layers in Assets/. Open it in Icon Composer (inside Xcode) or edit the
# files directly. Its outputs:
#   Assets.car    light, dark, tinted and clear icons for macOS 26+, plus the
#                 flattened icon earlier macOS versions show
#   AppIcon.icns  small legacy fallback
#
# Run this after editing the .icon and commit the outputs. build-app.sh only
# copies them, so builds and CI need no Xcode 26.
#
# Requires Xcode 26 or later: earlier actool versions cannot read .icon files.
set -euo pipefail
cd "$(dirname "$0")/.."

XCODE_DEV="/Applications/Xcode.app/Contents/Developer"
if [[ -z "${DEVELOPER_DIR:-}" && -d "$XCODE_DEV" ]]; then
    export DEVELOPER_DIR="$XCODE_DEV"
fi

MIN_OS="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Resources/Info.plist)"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

xcrun actool Resources/AppIcon.icon \
    --compile "$OUT" \
    --app-icon AppIcon \
    --include-all-app-icons \
    --platform macosx \
    --target-device mac \
    --minimum-deployment-target "$MIN_OS" \
    --output-partial-info-plist "$OUT/partial.plist" \
    --output-format human-readable-text \
    --errors --warnings --notices

# actool can report errors and still exit 0, so check for its outputs.
for f in Assets.car AppIcon.icns; do
    [[ -f "$OUT/$f" ]] || { echo "actool did not produce $f (Xcode 26 or later needed)" >&2; exit 1; }
    cp "$OUT/$f" "Resources/$f"
    echo "Wrote Resources/$f ($(du -h "Resources/$f" | cut -f1 | tr -d ' '))"
done
