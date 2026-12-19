#!/usr/bin/env bash
# Lend this machine's Ollama to the machine that runs sotaispace, only while work
# waits for it. Started every five minutes by install.sh.
# It only connects out, over SSH. No port of this machine is opened.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/lend.env"
export PATH="/opt/homebrew/bin:/usr/local/bin:/Applications/Ollama.app/Contents/Resources:$PATH"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3)
LOCAL="http://127.0.0.1:11434/api/tags"
log() { echo "[$(date '+%F %T')] $*"; }

LOCK="$DIR/.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
  kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null && exit 0
  rm -rf "$LOCK"; mkdir "$LOCK" || exit 1
fi
echo $$ > "$LOCK/pid"
ollama_pid=""
cleanup() {
  [ -n "$ollama_pid" ] && kill "$ollama_pid" 2>/dev/null && log "stopped Ollama"
  rm -rf "$LOCK"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

sotai="$(printf '%q' "$HOST_WORKSPACE/.sotai")"
"${SSH[@]}" "$HOST_SSH" "test -s $sotai/waiting/$MODEL"
case $? in
  0) ;;
  1) exit 0 ;;   # nothing waits for this machine
  *) log "cannot reach $HOST_SSH"; exit 0 ;;
esac

log "work is waiting on $HOST_SSH"
if ! curl -sf --max-time 3 -o /dev/null "$LOCAL"; then
  OLLAMA_HOST=127.0.0.1:11434 OLLAMA_CONTEXT_LENGTH="$OLLAMA_CONTEXT_LENGTH" ollama serve >> "$DIR/ollama.log" 2>&1 &
  ollama_pid=$!
  for _ in $(seq 1 30); do curl -sf --max-time 2 -o /dev/null "$LOCAL" && break; sleep 1; done
  curl -sf --max-time 3 -o /dev/null "$LOCAL" || { log "Ollama did not start; see $DIR/ollama.log"; exit 1; }
fi
# Keep a Mac from idle sleep meanwhile. Closing the lid still puts it to sleep;
# the work then waits, and continues the next time this script connects.
command -v caffeinate >/dev/null && caffeinate -i -w $$ &

# One connection holds the tunnel and runs the waiting work, so both end together.
"${SSH[@]}" -o ExitOnForwardFailure=yes -R "127.0.0.1:$TUNNEL_PORT:127.0.0.1:11434" "$HOST_SSH" \
  "bash $sotai/bin/run.sh --waiting $MODEL"
log "finished (exit $?)"
