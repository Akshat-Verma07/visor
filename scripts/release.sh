#!/bin/bash
# Builds Visor.app and zips it for a GitHub Release:
#   dist/Visor-<version>-<arch>.zip  (+ its SHA-256 checksum)
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)

./scripts/build-app.sh

ARCHS=$(lipo -archs build/Visor.app/Contents/MacOS/Visor)
ARCH_LABEL=$([[ "$ARCHS" == *" "* ]] && echo "universal" || echo "$ARCHS")

mkdir -p dist
ZIP="dist/Visor-$VERSION-$ARCH_LABEL.zip"
rm -f "$ZIP"
# ditto keeps the code signature and bundle metadata intact (plain zip can break them).
ditto -c -k --keepParent build/Visor.app "$ZIP"
shasum -a 256 "$ZIP" | tee "$ZIP.sha256"

cat <<EOF

Created $ZIP ($ARCHS)

To publish:
  1. git tag v$VERSION && git push origin v$VERSION
  2. GitHub → Releases → Draft a new release → choose tag v$VERSION
  3. Attach $ZIP and paste the install notes from the README
EOF
