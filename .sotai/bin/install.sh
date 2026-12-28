#!/usr/bin/env bash
# Create config.env and schedule the runs (launchd on macOS, systemd on Linux).
# Changes to the schedule in config.env take effect without running it again.
set -euo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"

for cmd in git curl perl openssl; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done

if [ ! -f "$SOTAI/config.env" ]; then
  sed "s/^NTFY_TOPIC=.*/NTFY_TOPIC=\"sotai-$(openssl rand -hex 12)\"/" "$SOTAI/config.example.env" > "$SOTAI/config.env"
  chmod 600 "$SOTAI/config.env"
fi
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
check_models
for m in $MODELS; do
  use_model "$m"
  command -v "${cmd[0]}" >/dev/null || { echo "Missing command for the model $m: ${cmd[0]} (see .sotai/config.env)" >&2; exit 1; }
  alive || echo "Note: the model $m does not respond now ($health)"
done
case "${JUDGE_MODE:-off}" in
  off) ;;
  log|act)
    command -v jq >/dev/null || { echo "Missing command: jq (the judge needs it)" >&2; exit 1; }
    curl -sf --max-time 5 "$JUDGE_URL/api/tags" | jq -e --arg m "$JUDGE_MODEL" 'any(.models[]; .name == $m)' >/dev/null 2>&1 \
      || echo "Note: the judge $JUDGE_MODEL is not available now at $JUDGE_URL"
    ;;
  *) echo "JUDGE_MODE must be off, log, or act: $JUDGE_MODE" >&2; exit 1 ;;
esac
printf 'export PATH=%q\n' "$PATH" > "$SOTAI/path.env"
schedule="$("$SOTAI/bin/schedule.sh" --show)" || exit 1
# Count start times from now on, so that installing does not start a run.
date +%s > "$SOTAI/.last-check"

case "$(uname)" in
  Darwin)
    plist="$HOME/Library/LaunchAgents/co.sotai.sotaispace.plist"
    mkdir -p "$(dirname "$plist")"
    xml() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'; }
    cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>co.sotai.sotaispace</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$(xml "$SOTAI/bin/schedule.sh")</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>$(xml "$PATH")</string></dict>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
  <key>StandardOutPath</key><string>$(xml "$SOTAI/run.log")</string>
  <key>StandardErrorPath</key><string>$(xml "$SOTAI/run.log")</string>
</dict>
</plist>
PLIST
    launchctl unload "$plist" 2>/dev/null || true
    launchctl load "$plist"
    ;;
  Linux)
    units="$HOME/.config/systemd/user"
    mkdir -p "$units"
    cat > "$units/sotaispace.service" <<UNIT
[Unit]
Description=sotaispace run, when it is due
[Service]
Type=oneshot
# Only run.sh gets the signal to stop, and it stops the rest.
KillMode=mixed
ExecStart=/usr/bin/env bash "$SOTAI/bin/schedule.sh"
Environment="PATH=$PATH"
StandardOutput=append:$SOTAI/run.log
StandardError=append:$SOTAI/run.log
UNIT
    cat > "$units/sotaispace.timer" <<UNIT
[Unit]
Description=Check every minute whether a sotaispace run is due
[Timer]
OnCalendar=minutely
AccuracySec=1s
[Install]
WantedBy=timers.target
UNIT
    systemctl --user daemon-reload
    systemctl --user enable sotaispace.timer
    systemctl --user restart sotaispace.timer
    echo "To keep it running while you are logged out: sudo loginctl enable-linger $USER"
    ;;
  *) echo "Unsupported system. Call $SOTAI/bin/schedule.sh every minute yourself." >&2; exit 1 ;;
esac

echo "$schedule"
case " ${NOTIFIERS[*]:-}" in *" ntfy "*) ;; *) NTFY_TOPIC="" ;; esac
[ -z "${NTFY_TOPIC:-}" ] || echo "Subscribe to this topic in the ntfy app: $NTFY_TOPIC"
