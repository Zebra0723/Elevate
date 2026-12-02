#!/bin/bash
# Installs or updates Elevate from the latest GitHub release.
set -euo pipefail

URL="https://github.com/Zebra0723/Elevate/releases/download/latest/Elevate.zip"
IDENTITY="Elevate Local Signing"
LOGIN_KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

# Elevate is signed with a certificate made on this Mac the first time, the
# same one for every update, so macOS remembers what you've allowed it to do
# (like seeing your screenshot folder) instead of asking again after updates.
# If anything here fails, the app keeps the signature it was built with.
make_identity() {
  local keychain="$1" password="${2:-}" dir
  dir="$(mktemp -d)"
  cat > "$dir/cert.cnf" <<'CNF'
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = Elevate Local Signing
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
  local ok=1
  if /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$dir/cert.cnf" \
       -keyout "$dir/key.pem" -out "$dir/cert.pem" >/dev/null 2>&1 &&
     /usr/bin/openssl pkcs12 -export -inkey "$dir/key.pem" -in "$dir/cert.pem" -name "$IDENTITY" \
       -passout pass:elevate -out "$dir/identity.p12" >/dev/null 2>&1 &&
     security import "$dir/identity.p12" -k "$keychain" -P elevate -T /usr/bin/codesign >/dev/null 2>&1; then
    ok=0
    # With the keychain's password (CI), let codesign use the key without asking.
    if [ -n "$password" ]; then
      security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null 2>&1 || true
    fi
  fi
  rm -rf "$dir"
  return $ok
}

sign_app() {
  local app="$1" keychain="$2" password="${3:-}"
  if ! security find-certificate -c "$IDENTITY" "$keychain" >/dev/null 2>&1; then
    echo "  making a signing certificate for Elevate (once)..."
    make_identity "$keychain" "$password" || return 1
  fi
  codesign --force --sign "$IDENTITY" --keychain "$keychain" "$app" >/dev/null 2>&1 || return 1
  codesign --verify "$app" >/dev/null 2>&1
}

# `install-mac.sh --sign-only <app> <keychain> [password]` just signs (CI checks this).
if [ "${1:-}" = "--sign-only" ]; then
  sign_app "$2" "$3" "${4:-}"
  exit $?
fi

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

echo "Signing Elevate so macOS remembers its permissions..."
echo "  (if macOS asks to let codesign use the \"$IDENTITY\" key, enter your Mac password and choose Always Allow)"
if sign_app /Applications/Elevate.app "$LOGIN_KEYCHAIN"; then
  echo "  signed"
else
  echo "  couldn't sign it here, so it keeps its own signature (macOS may ask for permissions again after updates)"
fi

VERSION="$(defaults read /Applications/Elevate.app/Contents/Info.plist CFBundleShortVersionString 2>/dev/null || echo unknown)"
echo "Done. Installed Elevate version $VERSION. Opening it now."
open /Applications/Elevate.app
