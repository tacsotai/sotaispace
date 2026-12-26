#!/usr/bin/env bash
# Lend this machine's model server (Ollama by default) to the machine that runs sotaispace,
# all the time. It stays connected; install.sh starts it again when it ended.
# It only connects out, over SSH. No port of this machine is opened.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/lend.env"
export PATH="/opt/homebrew/bin:/usr/local/bin:/Applications/Ollama.app/Contents/Resources:$PATH"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3)
# Ollama, unless lend.env names another server.
LOCAL_PORT="${LOCAL_PORT:-11434}"
LOCAL="${LOCAL_HEALTH:-http://127.0.0.1:$LOCAL_PORT/api/tags}"
[ -n "${SERVE-}" ] || SERVE=(env "OLLAMA_HOST=127.0.0.1:$LOCAL_PORT" "OLLAMA_CONTEXT_LENGTH=${OLLAMA_CONTEXT_LENGTH:-32768}" ollama serve)
log() { echo "[$(date '+%F %T')] $*"; }
[[ "$MODEL" =~ ^[A-Za-z0-9_]+$ ]] || { log "MODEL must be a model name from config.env: $MODEL"; exit 1; }

LOCK="$DIR/.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null && exit 0
  rm -rf "$LOCK"; mkdir "$LOCK" || exit 1
fi
echo $$ > "$LOCK/pid"
serve_pid=""; tunnel_pid=""
cleanup() {
  [ -n "$tunnel_pid" ] && kill "$tunnel_pid" 2>/dev/null
  [ -n "$serve_pid" ] && kill "$serve_pid" 2>/dev/null && log "stopped the model server"
  rm -rf "$LOCK"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if ! curl -sf --max-time 3 -o /dev/null "$LOCAL"; then
  "${SERVE[@]}" >> "$DIR/serve.log" 2>&1 &
  serve_pid=$!
  # llama-server answers only once the model is loaded.
  for _ in $(seq 1 "${SERVE_WAIT:-180}"); do
    curl -sf --max-time 2 -o /dev/null "$LOCAL" && break
    kill -0 "$serve_pid" 2>/dev/null || break
    sleep 1
  done
  curl -sf --max-time 3 -o /dev/null "$LOCAL" || { log "the model server did not start; see $DIR/serve.log"; exit 1; }
fi
# Keep a Mac from idle sleep meanwhile. Closing the lid still puts it to sleep;
# the work then waits, and continues when this script connects again.
command -v caffeinate >/dev/null && caffeinate -i -w $$ &

"${SSH[@]}" -N -o ExitOnForwardFailure=yes -R "127.0.0.1:$TUNNEL_PORT:127.0.0.1:$LOCAL_PORT" "$HOST_SSH" &
tunnel_pid=$!
sleep 5
kill -0 "$tunnel_pid" 2>/dev/null || { log "could not open the tunnel to $HOST_SSH"; exit 1; }
log "lending to $HOST_SSH"
silent=0
while kill -0 "$tunnel_pid" 2>/dev/null; do
  sleep 60
  # A busy server may miss one question. After five, start it again.
  if curl -sf --max-time 10 -o /dev/null "$LOCAL"; then silent=0; else silent=$((silent + 1)); fi
  [ "$silent" -lt 5 ] || { log "the model server does not respond"; exit 1; }
done
log "the connection to $HOST_SSH was lost"
