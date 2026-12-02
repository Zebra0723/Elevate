#!/bin/bash
# Builds Elevate.app (Apple Silicon + Intel) into build/ and zips it.
# Usage: scripts/bundle.sh [version]
# Expects the Now Playing helper to be built in vendor/mediaremote-adapter/build
# (the GitHub Actions workflow does that first).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.0.0}"
BUILD_NUMBER="${VERSION##*.}"
APP="build/Elevate.app"

rm -rf build
mkdir -p build

echo "Compiling Elevate $VERSION..."
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"

echo "Assembling $APP..."
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN_DIR/Elevate" "$APP/Contents/MacOS/Elevate"
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD_NUMBER/g" Support/Info.plist > "$APP/Contents/Info.plist"

# Now Playing helper (github.com/ungive/mediaremote-adapter, BSD 3-Clause).
MRA="vendor/mediaremote-adapter"
FRAMEWORK="$(find "$MRA/build" -maxdepth 3 -name MediaRemoteAdapter.framework -type d 2>/dev/null | head -1 || true)"
if [ -n "$FRAMEWORK" ]; then
  ditto "$FRAMEWORK" "$APP/Contents/Frameworks/MediaRemoteAdapter.framework"
  mkdir -p "$APP/Contents/Resources/MediaRemoteAdapter"
  cp "$MRA/bin/mediaremote-adapter.pl" "$APP/Contents/Resources/MediaRemoteAdapter/"
  cp "$MRA/LICENSE" "$APP/Contents/Resources/MediaRemoteAdapter/LICENSE"
  codesign --force --sign - "$APP/Contents/Frameworks/MediaRemoteAdapter.framework"
else
  echo "warning: MediaRemoteAdapter.framework not found; Now Playing will be unavailable" >&2
fi

codesign --force --sign - "$APP"
codesign --verify --verbose "$APP"

(cd build && ditto -c -k --keepParent Elevate.app Elevate.zip)
echo "Built $APP and build/Elevate.zip (version $VERSION)"
