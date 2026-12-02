#!/bin/bash
# Installs or updates Elevate from the latest GitHub release.
set -euo pipefail

URL="https://github.com/Zebra0723/Elevate/releases/download/latest/Elevate.zip"
TMP="$(mktemp -d)"

echo "Quitting Elevate if it is open..."
osascript -e 'quit app "Elevate"' >/dev/null 2>&1 || true
sleep 1
pkill -x Elevate >/dev/null 2>&1 || true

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
