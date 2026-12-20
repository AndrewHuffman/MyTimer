#!/bin/bash
# Builds MyTimer.app and installs it as /Applications/MyTimer.app, replacing
# any copy already there.
#
# If MyTimer is running (from anywhere, including build/), it is quit before
# the copy is replaced and the installed copy is opened afterwards. Timers
# survive this: they are saved on every edit.
#
# Takes the same optional environment variables as build-app.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/MyTimer.app"
DEST="/Applications/MyTimer.app"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

is_running() {
    [[ "$(osascript -e "application id \"$BUNDLE_ID\" is running")" == "true" ]]
}

# Build first, so a failed build leaves the installed copy and a running app alone.
Scripts/build-app.sh

WAS_RUNNING=0
if is_running; then
    WAS_RUNNING=1
    echo "Quitting running MyTimer"
    # One quit per instance; wait up to 5 seconds for all of them to exit.
    for _ in {1..50}; do
        is_running || break
        osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
        sleep 0.1
    done
    if is_running; then
        echo "MyTimer did not quit; quit it from its menu and run this again" >&2
        exit 1
    fi
fi

echo "Installing $DEST"
rm -rf "$DEST"
ditto "$APP" "$DEST"
codesign --verify --strict "$DEST"
# Tell Launch Services about the new copy so Finder and Spotlight pick up its
# icon and version, and prefer it over the one in build/.
"$LSREGISTER" -f "$DEST"

if [[ "$WAS_RUNNING" == "1" ]]; then
    echo "Opening $DEST"
    open "$DEST"
fi

echo "Installed $DEST ($(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist"))"
