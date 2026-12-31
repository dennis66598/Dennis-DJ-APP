#!/bin/bash
# Build the app and package it as ZIP + DMG with SHA-256 checksums.
# Usage: ./scripts/package_dmg.sh
# Environment: VERSION (default 2.0.0)
# Output: dist/DJ-Light-Engine-v$VERSION-macOS-arm64.zip
#         dist/DJ-Light-Engine-v$VERSION-macOS-arm64.dmg
#         dist/SHA256SUMS.txt
# The app is ad-hoc signed only (no Developer ID, not notarized).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
VERSION="${VERSION:-2.0.0}"
ARCH="$(uname -m)"
APP="$ROOT/build/DJ Light Engine.app"
DIST="$ROOT/dist"
NAME="DJ-Light-Engine-v${VERSION}-macOS-${ARCH}"

"$ROOT/scripts/build.sh"

rm -rf "$DIST"
mkdir -p "$DIST"

echo "[1/3] ZIP ..."
ditto -c -k --keepParent "$APP" "$DIST/$NAME.zip"

echo "[2/3] DMG ..."
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/DJ Light Engine.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "DJ Light Engine $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DIST/$NAME.dmg" >/dev/null

echo "[3/3] Checksums ..."
(
  cd "$DIST"
  shasum -a 256 "$NAME.zip" "$NAME.dmg" > SHA256SUMS.txt
  cat SHA256SUMS.txt
)
echo "Packages written to $DIST"
