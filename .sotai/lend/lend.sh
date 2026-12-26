#!/usr/bin/env bash
# Lend this machine's model server (Ollama by default) to the machine that runs sotaispace. Started every
# five minutes by install.sh. LEND_MODE in lend.env says when:
#   waiting  only while work waits for this machine
#   times    during set hours: it stays connected and starts the work itself
# It only connects out, over SSH. No port of this machine is opened.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=/dev/null
source "$DIR/lend.env"
# shellcheck source=../bin/hours.sh
source "$DIR/../bin/hours.sh"
export PATH="/opt/homebrew/bin:/usr/local/bin:/Applications/Ollama.app/Contents/Resources:$PATH"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3)
# Ollama, unless lend.env names another server.
LOCAL_PORT="${LOCAL_PORT:-11434}"
LOCAL="${LOCAL_HEALTH:-http://127.0.0.1:$LOCAL_PORT/api/tags}"
[ -n "${SERVE-}" ] || SERVE=(env "OLLAMA_HOST=127.0.0.1:$LOCAL_PORT" "OLLAMA_CONTEXT_LENGTH=${OLLAMA_CONTEXT_LENGTH:-32768}" ollama serve)
MODE="${LEND_MODE:-waiting}"
log() { echo "[$(date '+%F %T')] $*"; }
[[ "$MODEL" =~ ^[A-Za-z0-9_]+$ ]] || { log "MODEL must be a model name from config.env: $MODEL"; exit 1; }

# set_hours: are the set hours on now?
set_hours() { within_hours "$WORKDAY_HOURS" "$FREE_DAY_HOURS" "$DIR/holidays.txt"; }
[ "$MODE" = times ] && ! set_hours && exit 0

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

sotai="$(printf '%q' "$HOST_WORKSPACE/.sotai")"
if [ "$MODE" = waiting ]; then
  "${SSH[@]}" "$HOST_SSH" "test -s $sotai/waiting/$MODEL"
  case $? in
    0) ;;
    1) exit 0 ;;   # nothing waits for this machine
    *) log "cannot reach $HOST_SSH"; exit 0 ;;
  esac
  log "work is waiting on $HOST_SSH"
fi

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
# the work then waits, and continues the next time this script connects.
command -v caffeinate >/dev/null && caffeinate -i -w $$ &
# A mark left behind by a connection that broke while leaving would keep this
# machine out.
"${SSH[@]}" "$HOST_SSH" "rm -f $sotai/leaving/$MODEL" || { log "cannot reach $HOST_SSH"; exit 0; }

if [ "$MODE" = waiting ]; then
  # One connection holds the tunnel and runs the waiting work, so both end together.
  "${SSH[@]}" -o ExitOnForwardFailure=yes -R "127.0.0.1:$TUNNEL_PORT:127.0.0.1:$LOCAL_PORT" "$HOST_SSH" \
    "bash $sotai/bin/run.sh --waiting $MODEL"
  log "finished (exit $?)"
  exit 0
fi

"${SSH[@]}" -N -o ExitOnForwardFailure=yes -R "127.0.0.1:$TUNNEL_PORT:127.0.0.1:$LOCAL_PORT" "$HOST_SSH" &
tunnel_pid=$!
sleep 5
kill -0 "$tunnel_pid" 2>/dev/null || { log "could not open the tunnel to $HOST_SSH"; exit 1; }
log "lending to $HOST_SSH during the set hours"
next=0
while set_hours; do
  kill -0 "$tunnel_pid" 2>/dev/null || { log "the connection to $HOST_SSH was lost"; exit 1; }
  # Every five minutes, start a run there unless one is going on. It uses this
  # machine first when config.env there names it first.
  if [ "$(date +%s)" -ge "$next" ]; then
    "${SSH[@]}" "$HOST_SSH" "nohup bash $sotai/bin/schedule.sh --now >> $sotai/run.log 2>&1 < /dev/null &" \
      || log "could not start a run on $HOST_SSH"
    next=$(($(date +%s) + 300))
  fi
  sleep 60
done

# The session that uses this machine finishes, and the next one goes elsewhere.
log "the set hours ended"
if "${SSH[@]}" "$HOST_SSH" "mkdir -p $sotai/leaving && touch $sotai/leaving/$MODEL"; then
  while kill -0 "$tunnel_pid" 2>/dev/null; do
    "${SSH[@]}" "$HOST_SSH" "grep -qxF $MODEL $sotai/.lock/model 2>/dev/null || exit 1"
    [ $? = 1 ] && break   # 255: SSH failed; ask again
    sleep 60
  done
fi
kill "$tunnel_pid" 2>/dev/null; wait "$tunnel_pid" 2>/dev/null; tunnel_pid=""
"${SSH[@]}" "$HOST_SSH" "rm -f $sotai/leaving/$MODEL" || log "could not remove leaving/$MODEL on $HOST_SSH"
log "finished"
