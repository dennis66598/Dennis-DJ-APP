#!/bin/bash
# Build (if needed) and install DJ Light Engine.app.
# Usage: ./scripts/install.sh [--dest <dir>]
# Default destination: /Applications, falling back to ~/Applications when not writable.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP="$ROOT/build/DJ Light Engine.app"
DEST=""

while [ $# -gt 0 ]; do
  case "$1" in
    --dest) DEST="${2:-}"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

if [ ! -d "$APP" ]; then
  "$ROOT/scripts/build.sh"
fi

if [ -z "$DEST" ]; then
  if [ -w "/Applications" ]; then
    DEST="/Applications"
  else
    DEST="$HOME/Applications"
    mkdir -p "$DEST"
  fi
fi
mkdir -p "$DEST"

TARGET="$DEST/DJ Light Engine.app"
if [ -d "$TARGET" ]; then
  echo "Replacing existing $TARGET"
  rm -rf "$TARGET"
fi
ditto "$APP" "$TARGET"
echo "Installed: $TARGET"
echo "Open it from Launchpad/Applications, or run: open \"$TARGET\""
echo "Note: the app is ad-hoc signed (not notarized). If macOS blocks the first launch, right-click the app and choose Open."
