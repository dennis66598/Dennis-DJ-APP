#!/bin/bash
# Check that this Mac can build and run DJ Light Engine.
# Usage: ./scripts/bootstrap.sh
# This script only inspects the machine; it does not install packages or run remote code.
set -euo pipefail

fail=0

say() { printf '%s\n' "$*"; }
ok()  { printf '  [ok] %s\n' "$*"; }
bad() { printf '  [missing] %s\n' "$*"; fail=1; }

say "== DJ Light Engine environment check =="

# 1. macOS version (14 Sonoma or later)
mac_ver="$(sw_vers -productVersion 2>/dev/null || echo 0)"
mac_major="${mac_ver%%.*}"
if [ "${mac_major:-0}" -ge 14 ]; then
  ok "macOS $mac_ver (>= 14)"
else
  bad "macOS $mac_ver found, 14.0 or later is required"
fi

# 2. Architecture
arch="$(uname -m)"
if [ "$arch" = "arm64" ]; then
  ok "Apple Silicon ($arch)"
else
  say "  [note] $arch detected; the prebuilt release app is arm64-only, building from source on Intel is not tested"
fi

# 3. Swift toolchain (Xcode or Command Line Tools)
if command -v swift >/dev/null 2>&1; then
  swift_ver="$(swift --version 2>/dev/null | head -n 1)"
  ok "$swift_ver"
else
  bad "swift not found. Install Xcode or the Command Line Tools: xcode-select --install"
fi

# 4. Swift Testing macro plugin (only needed for Command Line Tools installs without full Xcode)
if [ -d "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing" ]; then
  ok "Swift Testing plugin found in Command Line Tools"
elif command -v xcodebuild >/dev/null 2>&1; then
  ok "Xcode found (xcodebuild available)"
else
  say "  [note] Swift Testing plugin not found and no Xcode detected; 'make test' may fail"
fi

# 5. Optional packaging tools
for tool in codesign hdiutil zip shasum; do
  if command -v "$tool" >/dev/null 2>&1; then
    ok "$tool available"
  else
    bad "$tool not found"
  fi
done

if [ "$fail" -ne 0 ]; then
  say ""
  say "Environment check failed. Fix the items marked [missing] and run again."
  exit 1
fi

say ""
say "Environment looks good. Next:"
say "  make build     # build build/DJ Light Engine.app (ad-hoc signed)"
say "  make test      # run the Swift Testing suite"
say "  make install   # copy the app to /Applications (or ~/Applications)"
