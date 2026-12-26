#!/usr/bin/env bash
# Keep lend.sh running on this machine: started every five minutes, unless it still runs.
#   install.sh [--remove]
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
plist="$HOME/Library/LaunchAgents/co.sotai.lend.plist"

if [ "${1:-}" = "--remove" ]; then
  if [ "$(uname)" = Darwin ]; then
    launchctl unload "$plist" 2>/dev/null || true
    rm -f "$plist"
    echo "Removed."
  else
    echo "Remove the lend.sh line with: crontab -e"
  fi
  exit 0
fi

if [ ! -f "$DIR/lend.env" ]; then
  cp "$DIR/lend.example.env" "$DIR/lend.env"
  echo "Fill in $DIR/lend.env, then run this again."
  exit 0
fi
# shellcheck source=/dev/null
source "$DIR/lend.env"
[[ "$MODEL" =~ ^[A-Za-z0-9_]+$ ]] || { echo "MODEL must be a model name from config.env: $MODEL" >&2; exit 1; }
ssh -o BatchMode=yes -o ConnectTimeout=10 "$HOST_SSH" "test -f $(printf '%q' "$HOST_WORKSPACE/.sotai/config.env")" \
  || { echo "Cannot log in to $HOST_SSH with a key, or sotaispace is not installed in $HOST_WORKSPACE there." >&2; exit 1; }

if [ "$(uname)" != Darwin ]; then
  echo "Add this line with: crontab -e"
  echo "*/5 * * * * bash $(printf '%q' "$DIR/lend.sh") >> $(printf '%q' "$DIR/lend.log") 2>&1"
  exit 0
fi
xml() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
mkdir -p "$(dirname "$plist")"
cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>co.sotai.lend</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$(xml "$DIR/lend.sh")</string></array>
  <key>StartInterval</key><integer>300</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$(xml "$DIR/lend.log")</string>
  <key>StandardErrorPath</key><string>$(xml "$DIR/lend.log")</string>
</dict>
</plist>
PLIST
launchctl unload "$plist" 2>/dev/null || true
launchctl load "$plist"
echo "This machine lends \"$MODEL\" to $HOST_SSH all the time. Log: $DIR/lend.log"
