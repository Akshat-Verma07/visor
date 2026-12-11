#!/bin/bash
# Builds build/NotchUse.app from the Swift package.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/NotchUse.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/NotchUse "$APP/Contents/MacOS/NotchUse"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature: enough for macOS to remember permissions (Calendar, Location, Automation).
codesign --force --sign - "$APP"

echo "Built $APP"
