#!/bin/bash
# Builds build/Visor.app from the Swift package.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/Visor.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Visor "$APP/Contents/MacOS/Visor"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature: enough for macOS to remember permissions (Calendar, Automation).
codesign --force --sign - "$APP"

echo "Built $APP"
