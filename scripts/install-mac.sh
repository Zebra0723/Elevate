#!/bin/bash
# Installs or updates Elevate from the latest GitHub release.
set -euo pipefail

URL="https://github.com/Zebra0723/Elevate/releases/download/latest/Elevate.zip"
TMP="$(mktemp -d)"

echo "Quitting Elevate if it is open..."
osascript -e 'quit app "Elevate"' >/dev/null 2>&1 || true
sleep 1
pkill -x Elevate >/dev/null 2>&1 || true

# Only one app should draw on the notch: quit boring.notch, Atoll and friends.
# Matched by where the app lives, since their process names vary.
# (Elevate also quits them whenever they start; turn that off in its menu.)
echo "Quitting other notch apps..."
for NAME in "boringNotch" "boring.notch" "TheBoringNotch" "Atoll" "DynamicIsland" "NotchNook" \
            "Alcove" "DynamicNotch" "NotchDrop" "MewNotch" "NotchFree" "Dynamic Lake" "DynamicLake" \
            "MediaMate" "Notchmeister"; do
  if pgrep -if "/$NAME.app/" >/dev/null 2>&1 || pgrep -xi "$NAME" >/dev/null 2>&1; then
    pkill -9 -if "/$NAME.app/" >/dev/null 2>&1 || true
    pkill -9 -xi "$NAME" >/dev/null 2>&1 || true
    echo "  quit $NAME"
  fi
done

echo "Downloading Elevate..."
curl -fL --progress-bar -o "$TMP/Elevate.zip" "$URL"

echo "Installing..."
ditto -x -k "$TMP/Elevate.zip" "$TMP"
rm -rf /Applications/Elevate.app
ditto "$TMP/Elevate.app" /Applications/Elevate.app
xattr -cr /Applications/Elevate.app
rm -rf "$TMP"

VERSION="$(defaults read /Applications/Elevate.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo unknown)"
echo "Done. Installed Elevate version $VERSION. Opening it now."
open /Applications/Elevate.app
