#!/bin/bash
# Sends a debug command to the running NotchUse.
# Usage: ./scripts/debug.sh home|shelf|focus|collapse|pomodoro-test|snapshot|calendar-sample|open-player|shelf-add:/path/to/file
cmd="${1:?usage: debug.sh home|shelf|focus|collapse|pomodoro-test|snapshot|shelf-add:/path}"
swift - "$cmd" <<'EOF'
import Foundation
DistributedNotificationCenter.default().postNotificationName(
    Notification.Name("com.notchuse.debug"), object: CommandLine.arguments[1],
    userInfo: nil, deliverImmediately: true)
EOF
