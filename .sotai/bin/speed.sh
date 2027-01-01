# How fast a model reads and writes on this machine, and how long its sessions may
# take. Sourced by run.sh. Works with bash 3.2.
#
# speeds.tsv has one line for each measurement: when (seconds), model, a checksum of
# its command and of the model its server has loaded, and how many tokens it reads and
# writes in a second. When the checksum changes, it is measured again.
SPEEDS="$SOTAI/speeds.tsv"

# What a long session reads and writes. In the first trial, 14 sessions of a local model
# read up to 61000 new tokens and wrote up to 16000. A session gets twice that time.
SESSION_READS=60000
SESSION_WRITES=20000

# model_ids <address>: the models on this server, one on each line
model_ids() {
  curl -sf --max-time 10 "$1/v1/models" | grep -oE '"id" *: *"[^"]+"' | sed 's/.*"\([^"]*\)"$/\1/' | sort -u
}

# served <address>: the model on this server. Fails when there is none or more than
# one, or when the server does not have the OpenAI API, as most servers do.
served() {
  local ids
  ids="$(model_ids "$1")"
  [ -n "$ids" ] && [ "$(printf '%s\n' "$ids" | wc -l)" -eq 1 ] && echo "$ids"
}

# ask <address> <model> <prompt> <most tokens to write> <field>: print how many tokens
# the field of the answer counts, and the seconds it took
ask() {
  local out
  out="$(curl -sf --max-time 600 -w '\n%{time_total}' -H 'Content-Type: application/json' "$1/v1/chat/completions" \
    -d "{\"model\":\"$2\",\"max_tokens\":$4,\"messages\":[{\"role\":\"user\",\"content\":\"$3\"}]}")" || return 1
  echo "$(printf '%s\n' "$out" | grep -oE "\"$5\" *: *[0-9]+" | grep -oE '[0-9]+$' | head -n 1) $(printf '%s\n' "$out" | tail -n 1)"
}

# speed: print how many tokens the model $m reads and writes in a second, from the
# last measurement. Fails when there is none for what its server has loaded.
speed() {
  local id
  [ "$health" != - ] && id="$(served "$(address)")" || return 1
  awk -F '\t' -v m="$m" -v id="$(command_id) $id" '$2 == m && $3 == id { r = $4; w = $5 } END { if (!r) exit 1; print r, w }' "$SPEEDS" 2>/dev/null
}

# measure: measure the model $m, unless that is done. Only while nothing else uses it.
# The numbers are new each time, or a server that remembers a prompt would look fast.
# It reads twice, and the second time counts: a model that was idle for a while read at a
# third of its speed at first.
measure() {
  local at id numbers i n s read write turn
  [ "$health" != - ] && ! speed >/dev/null || return 0
  at="$(address)"; id="$(served "$at")" || return 0
  for turn in 1 2; do
    numbers=""
    for ((i = 0; i < 250; i++)); do numbers="$numbers $RANDOM"; done
    read -r n s <<< "$(ask "$at" "$id" "Answer OK.$numbers" 1 prompt_tokens)"
    read="$(per_second "$n" "$s")"
  done
  read -r n s <<< "$(ask "$at" "$id" "Count from 1 to 500." 100 completion_tokens)"
  write="$(per_second "$n" "$s")"
  if [ -z "$read" ] || [ -z "$write" ]; then log "could not measure how fast $m is"; return; fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$(date +%s)" "$m" "$(command_id) $id" "$read" "$write" >> "$SPEEDS"
  log "$m reads $read and writes $write tokens per second. Its sessions may take $(first_limit) seconds"
}
per_second() { awk -v n="$1" -v s="$2" 'BEGIN { if (n > 0 && s > 0) printf "%.1f", n / s }'; }

# first_limit: how many seconds a session of the model $m may take. With
# SESSION_TIMEOUT=auto, twice what a long session needs at its speed, in half hours,
# from two to six hours. Two hours when the speed is not known. session_limit in
# sessions.sh fits it to what the sessions show.
first_limit() {
  local s
  [ "${SESSION_TIMEOUT:-auto}" = auto ] || { echo "$SESSION_TIMEOUT"; return; }
  s="$(speed)" || { echo 7200; return; }
  awk -v r="${s% *}" -v w="${s#* }" -v reads="$SESSION_READS" -v writes="$SESSION_WRITES" 'BEGIN {
    s = 2 * (reads / r + writes / w); s = int((s + 1799) / 1800) * 1800
    if (s < 7200) s = 7200
    if (s > 21600) s = 21600
    print s }'
}
