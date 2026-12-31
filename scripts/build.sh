#!/bin/bash
# Build build/DJ Light Engine.app (Release, ad-hoc signed).
# Usage: ./scripts/build.sh [--open]
# Environment: VERSION (default 2.0.0), BUILD_NUMBER (default 2)
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="DJ Light Engine"
EXEC_NAME="DJLightEngine"
APP="$ROOT/build/$APP_NAME.app"
VERSION="${VERSION:-2.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-2}"

echo "[1/4] swift build -c release ..."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN="$BIN_DIR/$EXEC_NAME"
if [ ! -x "$BIN" ]; then
  echo "Executable not found: $BIN" >&2
  exit 1
fi

echo "[2/4] Assembling $APP ..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$EXEC_NAME"
chmod +x "$APP/Contents/MacOS/$EXEC_NAME"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleName</key>
    <string>DJ Light Engine</string>
    <key>CFBundleDisplayName</key>
    <string>DJ Light Engine</string>
    <key>CFBundleIdentifier</key>
    <string>com.djlightengine.app</string>
    <key>CFBundleExecutable</key>
    <string>DJLightEngine</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>DJ Light Engine reads audio input devices (such as a BlackHole loopback device) only when the optional loopback capture mode is selected.</string>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright (c) 2026 DJ Light Engine contributors. MIT License.</string>
</dict>
</plist>
PLIST

echo "[3/4] ad-hoc signing ..."
if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP"
  codesign --verify --deep --strict "$APP" && echo "Signature verified (ad-hoc)"
else
  echo "codesign not available; skipping signing" >&2
fi

echo "[4/4] Done: $APP"
if [ "${1:-}" = "--open" ]; then
  open "$APP"
fi
