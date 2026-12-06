#!/bin/bash
# Builds and opens "Spaceboard Preview.app": the same app with its own bundle id and settings,
# so it can run next to an installed Spaceboard without the two getting mixed up.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-app.sh >/dev/null
pkill -f "Spaceboard Preview.app" 2>/dev/null || true
P="build/Spaceboard Preview.app"
rm -rf "$P"
cp -R build/Spaceboard.app "$P"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.example.spaceboard.preview" \
                        -c "Set :CFBundleName Spaceboard Preview" "$P/Contents/Info.plist"
codesign --force --sign - "$P" 2>/dev/null
open "$P"
echo "Opened $P"
