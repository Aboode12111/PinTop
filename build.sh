#!/usr/bin/env bash
# Builds PinTop.app from source. Needs Xcode or the Command Line Tools
# (run `xcode-select --install` once if `swift` is missing).
#
#   ./build.sh            build PinTop.app in this folder
#   ./build.sh install    build, then copy it to /Applications and open it
#
# Optional environment variables:
#   UNIVERSAL=1           build one app that runs on Apple silicon and Intel Macs
#   VERSION=1.2.0         version number shown in About
#   SIGN_IDENTITY="..."   signing certificate name. A stable certificate keeps the
#                         Accessibility and Screen Recording permissions across
#                         rebuilds; the default ad-hoc signature does not.
set -euo pipefail
cd "$(dirname "$0")"

APP="PinTop.app"
IDENTITY="${SIGN_IDENTITY:--}"

ARCH_ARGS=()
LABEL="release"
if [ "${UNIVERSAL:-0}" = "1" ]; then
  ARCH_ARGS=(--arch arm64 --arch x86_64)
  LABEL="release, Apple silicon + Intel"
fi

echo "▸ Compiling ($LABEL)…"
swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"}
BIN_DIR="$(swift build -c release ${ARCH_ARGS[@]+"${ARCH_ARGS[@]}"} --show-bin-path)"

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/PinTop" "$APP/Contents/MacOS/PinTop"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -n "${VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER:-$VERSION}" "$APP/Contents/Info.plist"
fi

echo "▸ Signing ($IDENTITY)…"
if [ "$IDENTITY" = "-" ]; then
  codesign --force --deep --options runtime --sign - "$APP"
else
  codesign --force --deep --options runtime --timestamp --sign "$IDENTITY" "$APP"
fi
codesign --verify --verbose=1 "$APP"

echo "✓ Built $(pwd)/$APP"

if [ "${1:-}" = "install" ]; then
  pkill -x PinTop 2>/dev/null || true
  rm -rf "/Applications/$APP"
  cp -R "$APP" /Applications/
  echo "✓ Installed to /Applications/$APP"
  open "/Applications/$APP"
fi
