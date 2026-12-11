#!/bin/bash
# Builds NotchUse, copies it to ~/Applications and registers a LaunchAgent
# so it starts every time you log in (and restarts if it crashes).
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh

LABEL="com.notchuse.app"
DEST="$HOME/Applications/NotchUse.app"
AGENT="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

# Stop the running copy before replacing it.
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -x NotchUse 2>/dev/null || true

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"
rm -rf "$DEST"
cp -R build/NotchUse.app "$DEST"

cat > "$AGENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$DEST/Contents/MacOS/NotchUse</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardErrorPath</key>
    <string>$HOME/Library/Logs/NotchUse.log</string>
    <key>StandardOutPath</key>
    <string>$HOME/Library/Logs/NotchUse.log</string>
</dict>
</plist>
EOF

launchctl bootstrap "$DOMAIN" "$AGENT"
echo "Installed to $DEST and started. It will launch at every login."
echo "Quitting from the notch's power button stops it until next login."
