#!/usr/bin/env bash
# Remove the schedule. Projects, config.env, and work folders stay.
set -u
case "$(uname)" in
  Darwin)
    plist="$HOME/Library/LaunchAgents/co.sotai.sotaispace.plist"
    launchctl unload "$plist" 2>/dev/null
    rm -f "$plist"
    ;;
  Linux)
    systemctl --user disable --now sotaispace.timer 2>/dev/null
    rm -f "$HOME/.config/systemd/user/sotaispace.service" "$HOME/.config/systemd/user/sotaispace.timer"
    systemctl --user daemon-reload
    ;;
esac
rm -f "$(dirname "$0")/../.last-check"
echo "The schedule is removed."
