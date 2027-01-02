#!/usr/bin/env bash
# Create config.env and schedule the runs (launchd on macOS, systemd on Linux).
#   install.sh                              asks which agent to use, the first time
#   install.sh claude                       with Claude Code, without asking
#   install.sh local [<server> [<model>]]   with a local model, through OpenCode, without
#     asking. The server is http://127.0.0.1:11434 (Ollama) unless you name another one
#     with the OpenAI API. The model can be left out when the server has only one.
# Changes to the schedule in config.env take effect without running it again.
set -euo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"

for cmd in git curl perl openssl; do
  command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done

# local_model [<server> [<model>]]: set server and model, or say what is missing
local_model() {
  local ids
  server="${1:-http://127.0.0.1:11434}"; server="${server%/}"; server="${server%/v1}"; model="${2:-}"
  [[ "$server" =~ ^https?://[A-Za-z0-9.:_-]+$ ]] || { echo "Not the address of a server: $server" >&2; return 1; }
  ids="$(model_ids "$server")" || true
  [ -n "$ids" ] || { echo "No model at $server. Start the server and load a model first." >&2; return 1; }
  if [ -z "$model" ] && [ "$(printf '%s\n' "$ids" | wc -l)" -eq 1 ]; then model="$ids"; fi
  if ! printf '%s\n' "$ids" | grep -qxF -- "$model"; then
    echo "Name one of the models at $server: $0 local $server <model>" >&2
    printf '%s\n' "$ids" | sed 's/^/  /' >&2
    return 1
  fi
  [[ "$model" =~ ^[A-Za-z0-9._:/@+-]+$ ]] || { echo "Cannot use a model with this name: $model" >&2; return 1; }
}

# choose: ask for the agent, and for the server of a local model. Sets choice.
choose() {
  local n server
  printf 'Which agent does the work?\n  1  Claude Code\n  2  A local model, through OpenCode\nNumber [1]: '
  read -r n || return 1
  case "${n:-1}" in
    1) choice=(claude) ;;
    2) printf 'Address of the model server [http://127.0.0.1:11434]: '
       read -r server || return 1
       choice=(local "${server:-http://127.0.0.1:11434}") ;;
    *) echo "Answer 1 or 2." >&2; return 1 ;;
  esac
}

if [ $# -eq 0 ] && [ ! -f "$SOTAI/config.env" ] && [ -t 0 ]; then
  choose || exit 1
  set -- "${choice[@]}"
fi
case "${1:-}" in
  ''|claude) ;;
  local)
    [ ! -f "$SOTAI/config.env" ] \
      || { echo "$SOTAI/config.env is there already. Change the models in it, or move it away first." >&2; exit 1; }
    # shellcheck source=speed.sh
    source "$SOTAI/bin/speed.sh"
    shift; local_model "$@" || exit 1
    ;;
  *) echo "usage: $0 [claude | local [<server> [<model>]]]" >&2; exit 1 ;;
esac

created=""
if [ ! -f "$SOTAI/config.env" ]; then
  created=yes
  settings="s/^NTFY_TOPIC=.*/NTFY_TOPIC=\"sotai-$(openssl rand -hex 12)\"/"
  if [ -n "${model:-}" ]; then
    sed -e "s,http://127.0.0.1:11434/v1,$server/v1," -e "s,\"qwen3.8:latest\": {[^}]*},\"$model\": { \"name\": \"$model\" }," \
      -e 's/This machine (Ollama)/Local/' "$SOTAI/templates/opencode.json" > "$SOTAI/opencode.json"
    settings="$settings
s,^# model local .*,model local step $server/v1/models opencode run --standalone --auto --model local/$model\\
export OPENCODE_CONFIG=\"\$SOTAI/opencode.json\","
    for phase in INCEPTION CONSTRUCTION OPERATION; do settings="$settings
s/^${phase}_MODELS=.*/${phase}_MODELS=\"local\"/"; done
  fi
  sed "$settings" "$SOTAI/config.example.env" > "$SOTAI/config.env"
  chmod 600 "$SOTAI/config.env"
fi
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
check_models
# shellcheck disable=SC2086
for m in $(printf '%s\n' $INCEPTION_MODELS $CONSTRUCTION_MODELS $OPERATION_MODELS ${STRONG_MODEL:-} | sort -u); do
  use_model "$m"
  if ! command -v "${cmd[0]}" >/dev/null; then
    echo "Missing command for the model $m: ${cmd[0]} (see .sotai/config.env)" >&2
    # Settings that were just made must not stand in the way of another choice.
    [ -z "$created" ] || { rm -f "$SOTAI/config.env"; echo "Install it, or use a local model: $0 local" >&2; }
    exit 1
  fi
  alive || echo "Note: the model $m does not respond now ($health)"
done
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
