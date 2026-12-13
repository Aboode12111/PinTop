#!/usr/bin/env bash
# Builds PinTop.app and wraps it in dist/PinTop.dmg: open the disk image,
# drag PinTop onto the Applications folder, done.
#
#   ./scripts/make-dmg.sh
#
# Uses `create-dmg` (brew install create-dmg) for the styled window with the
# background arrow. Without it, falls back to a plain disk image that still has
# the Applications shortcut.
set -euo pipefail
cd "$(dirname "$0")/.."

UNIVERSAL="${UNIVERSAL:-1}" ./build.sh

DIST="dist"
DMG="$DIST/PinTop.dmg"
STAGE="$(mktemp -d)"
WORK="$(mktemp -d)"
trap 'rm -rf "$STAGE" "$WORK"' EXIT

rm -rf "$DIST"
mkdir -p "$DIST"
cp -R PinTop.app "$STAGE/"

# Retina-ready background: combine the 1x and 2x images into one TIFF.
BG="Resources/dmg-background.png"
if command -v tiffutil >/dev/null 2>&1 && [ -f Resources/dmg-background@2x.png ]; then
  tiffutil -cathidpicheck Resources/dmg-background.png Resources/dmg-background@2x.png \
    -out "$WORK/background.tiff" >/dev/null 2>&1 && BG="$WORK/background.tiff"
fi

styled=0
if command -v create-dmg >/dev/null 2>&1; then
  echo "▸ Creating styled disk image…"
  # Finder scripting can be slow on build machines, so give it a few tries.
  for attempt in 1 2 3; do
    rm -f "$DMG" "$DIST"/rw.*.dmg
    if create-dmg \
        --volname "PinTop" \
        --volicon Resources/AppIcon.icns \
        --background "$BG" \
        --window-pos 200 120 \
        --window-size 660 420 \
        --icon-size 128 \
        --text-size 13 \
        --icon "PinTop.app" 170 205 \
        --hide-extension "PinTop.app" \
        --app-drop-link 490 205 \
        --no-internet-enable \
        "$DMG" "$STAGE/"; then
      styled=1
      break
    fi
    echo "  create-dmg attempt $attempt failed, retrying…"
    sleep 5
  done
fi

if [ "$styled" = "0" ]; then
  echo "▸ Creating plain disk image…"
  ln -s /Applications "$STAGE/Applications"
  rm -f "$DMG"
  hdiutil create -volname "PinTop" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
fi

if [ -n "${SIGN_IDENTITY:-}" ] && [ "${SIGN_IDENTITY}" != "-" ]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi

echo "✓ $(pwd)/$DMG"
