#!/bin/bash
# Removes the login agent and the installed app. Shelf files are kept unless you pass --purge.
set -uo pipefail
LABEL="io.github.akshat-verma07.visor"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
pkill -x Visor 2>/dev/null
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
rm -rf "$HOME/Applications/Visor.app"
if [[ "${1:-}" == "--purge" ]]; then
  rm -rf "$HOME/Library/Application Support/Visor"
  defaults delete "$LABEL" 2>/dev/null
fi
echo "Visor removed."
