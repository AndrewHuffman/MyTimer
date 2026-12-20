#!/bin/bash
# Regenerates Resources/AppIcon.icns from Resources/AppIcon.svg.
#
# Run this after editing the SVG and commit both files. build-app.sh only
# copies the committed .icns, so builds (and CI) need no SVG renderer.
#
# Requires rsvg-convert (brew install librsvg); iconutil ships with macOS.
set -euo pipefail
cd "$(dirname "$0")/.."

SVG="Resources/AppIcon.svg"
ICNS="Resources/AppIcon.icns"

command -v rsvg-convert >/dev/null || { echo "rsvg-convert not found: brew install librsvg" >&2; exit 1; }

ICONSET="$(mktemp -d)/AppIcon.iconset"
trap 'rm -rf "$(dirname "$ICONSET")"' EXIT
mkdir -p "$ICONSET"

# Each point size at 1x and 2x, named as iconutil expects.
for size in 16 32 128 256 512; do
    rsvg-convert -w "$size" -h "$size" "$SVG" -o "$ICONSET/icon_${size}x${size}.png"
    rsvg-convert -w "$((size * 2))" -h "$((size * 2))" "$SVG" -o "$ICONSET/icon_${size}x${size}@2x.png"
done

iconutil --convert icns --output "$ICNS" "$ICONSET"
echo "Wrote $ICNS ($(du -h "$ICNS" | cut -f1 | tr -d ' '))"
