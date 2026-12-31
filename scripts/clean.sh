#!/bin/bash
# Remove build products and local distribution artifacts for this checkout.
# Usage: ./scripts/clean.sh [--all]
#   default : remove build/ and dist/
#   --all   : also run 'swift package clean' and remove .build/
set -euo pipefail
cd "$(dirname "$0")/.."

rm -rf build dist
echo "Removed build/ and dist/"

if [ "${1:-}" = "--all" ]; then
  rm -rf .build
  swift package clean >/dev/null 2>&1 || true
  echo "Removed .build/"
fi
