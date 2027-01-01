# How the sessions of each model go: how long they take, and how they end.
# Sourced by run.sh. Works with bash 3.2.
#
# sessions.tsv has one line for each session: its start (seconds), how many seconds it
# took, model, a checksum of the model's command, project, phase, issue, its number in
# that run, how it ended, whether the work moved on (moved or still), and how many
# replies met the output limit. It holds no text from prompts, issues, or code.
#
# How it ended: done (the phase is finished), blocked or stuck (the model said so),
# timeout (SESSION_TIMEOUT), error (any other failure), pass or fail (a review), or
# open: there is more to do.
SESSIONS="$SOTAI/sessions.tsv"

# The model $m with another command is another model: its old records say nothing.
command_id() { printf '%s\n' "${cmd[*]}" | cksum | cut -d ' ' -f 1; }

# cut_replies <log> <size before>: replies since then that met the output limit, as
# OpenCode reports it. Other agents do not say it in their log.
cut_replies() {
  tail -c "+$(($2 + 1))" "$1" 2>/dev/null | grep -cF 'because the output token limit (stop reason: length) was reached'
}

# keep_session <start> <phase> <issue> <number> <end> <moved|still> <log> <size before>:
# for the model $m and the project in $name
keep_session() {
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$(($(date +%s) - $1))" "$m" "$(command_id)" \
    "$name" "$2" "$3" "$4" "$5" "$6" "$(cut_replies "$7" "$8")" >> "$SESSIONS"
}

# work_size <phase>: how much a session of the "step" model $m gets: small, normal, or
# large. WORK_SIZE=auto starts from the measured speed: small when a long session needs
# more than 40 minutes. Then its records in this phase count, oldest first. Two sessions
# stopped at the time limit make it smaller, and it never grows again. Five in a row that
# moved on within a quarter of the limit make it large, but not on a slow machine.
work_size() {
  local s
  [ "${WORK_SIZE:-auto}" = auto ] || { echo "$WORK_SIZE"; return; }
  s="$(speed)" || s="0 0"
  { cat "$SESSIONS" 2>/dev/null; :; } | awk -F '\t' -v m="$m" -v p="$1" -v id="$(command_id)" -v limit="$(first_limit)" \
      -v r="${s% *}" -v w="${s#* }" -v reads="$SESSION_READS" -v writes="$SESSION_WRITES" '
    BEGIN { size = 2; if (r > 0 && w > 0 && reads / r + writes / w > 2400) { size = 1; fixed = 1 } }
    $3 != m || $6 != p || $4 != id { next }
    $9 == "timeout" { quick = 0; if (++late == 2) { late = 0; fixed = 1; if (size > 1) size-- } next }
    ($9 == "open" || $9 == "done") && $10 == "moved" && $11 == 0 && $2 < limit / 4 { if (++quick == 5 && !fixed) size = 3; next }
    { quick = 0 }
    END { split("small normal large", name, " "); print name[size] }'
}

# fitted_limit <phase>: how many seconds a session of the model $m may take, and then the
# sessions that say so. With SESSION_TIMEOUT=auto, two in a row that were stopped while
# they were getting on make it half as long again, up to six hours: what comes after has
# to read everything again. Two in a row with nothing to show take one such step back.
# Only sessions that had the time of now count. A "step" model gets smaller work first.
fitted_limit() {
  local first
  first="$(first_limit)"
  if [ "${SESSION_TIMEOUT:-auto}" != auto ] || { [ "${mode:-}" = step ] && [ "$(work_size "$1")" != small ]; }; then
    echo "$first"; return
  fi
  { cat "$SESSIONS" 2>/dev/null; :; } | awk -F '\t' -v m="$m" -v p="$1" -v id="$(command_id)" -v first="$first" '
    function at(n, s) { s = first; while (n-- > 0) s = int((s * 1.5 + 1799) / 1800) * 1800; return s > 21600 ? 21600 : s }
    BEGIN { now = first + 0 }
    $3 != m || $6 != p || $4 != id { next }
    $9 != "timeout" { late = lost = 0; next }
    $2 < now - 60 { next }
    { one = $5 " #" $7 " session " $8 }
    $10 == "moved" { lost = 0; if (++late == 2) { late = 0; if (now < 21600) { now = at(++step); why[step] = last ", " one } } last = one; next }
    { late = 0; if (++lost == 2) { lost = 0; if (step > 0) now = at(--step) } }
    END { print now, (step > 0 ? why[step] : "") }'
}
session_limit() { local s; s="$(fitted_limit "$1")"; echo "${s%% *}"; }

# was_cut_off <phase> <issue>: was a session on this issue stopped at the time limit?
was_cut_off() {
  awk -F '\t' -v n="$name" -v p="$1" -v i="$2" '$5 == n && $6 == p && $7 == i && $9 == "timeout" { f = 1 } END { exit !f }' "$SESSIONS" 2>/dev/null
}

# size_basis: for the records of the model $m in one phase on standard input, what its
# size rests on, and how long it takes until they can say more
size_basis() {
  [ "${WORK_SIZE:-auto}" = auto ] || { echo "set in config.env"; return; }
  awk -F '\t' '{ all += $2 } $9 == "timeout" { late++ }
    END {
      if (late > 1) print "from " NR " sessions, " late " of them stopped at the time limit"
      else if (NR >= 5) print "from " NR " sessions"
      else { k = 5 - NR; print "a first value. " k " more session" (k > 1 ? "s" : "") " can tell, about " int(k * all / NR / 60 + 0.5) " min of work" }
    }'
}

# show_sessions: for the developer, what the latest sessions of each model show, and
# which settings they speak for. It changes nothing.
show_sessions() {
  local m p id rows limit mode health cmd
  [ -s "$SESSIONS" ] || { echo "There are no records of sessions yet."; return; }
  while IFS='	' read -r m p; do
    case " $MODELS " in *" $m "*) ;; *) continue ;; esac
    use_model "$m"; id="$(command_id)"
    rows="$(awk -F '\t' -v m="$m" -v p="$p" -v id="$id" '$3 == m && $6 == p && $4 == id' "$SESSIONS" | tail -n 30)"
    [ -n "$rows" ] || continue
    printf '%s\n' "$rows" | sort -t '	' -k 2,2n | awk -F '\t' -v m="$m" -v p="$p" '
      function t(s) { return s < 3600 ? int(s / 60 + 0.5) " min" : int(s / 3600) " h " int(s % 3600 / 60) " min" }
      { s[NR] = $2; all += $2; n[$9]++; if ($10 == "still" && $9 == "open") still++ }
      END {
        printf "%s, %s: %d sessions, %s in all, half of them up to %s, the longest %s\n", m, p, NR, t(all), t(s[int((NR + 1) / 2)]), t(s[NR])
        k = split("done pass fail open blocked stuck timeout error", name, " ")
        for (i = 1; i <= k; i++) if (n[name[i]]) out = out (out ? ", " : "") n[name[i]] " " name[i]
        print "  ended: " out (still ? " (" still " without progress)" : "")
      }'
    propose "$p" <<< "$rows"
    limit="$(fitted_limit "$p")"
    [ "${limit#* }" = "$limit" ] || [ -z "${limit#* }" ] \
      || echo "  Time for one session: $((${limit%% *} / 60)) minutes, at first $(($(first_limit) / 60)). It ran out while it was getting on: ${limit#* }"
    [ "$mode" != step ] || echo "  Work for one session: $(work_size "$p"), $(size_basis <<< "$rows")"
  done <<< "$(cut -f 3,6 "$SESSIONS" | sort -u)"
}

# propose <phase>: what the records of the model $m on standard input, oldest first, speak for. One
# session may be chance, so it takes two.
propose() {
  awk -F '\t' -v limit="$(session_limit "$1")" -v auto="$([ "${SESSION_TIMEOUT:-auto}" != auto ] || echo 1)" '
    function add(list) { return list (list ? ", " : "") $5 " #" $7 " session " $8 }
    $9 == "timeout" && $10 == "moved" { late++; lates = add(lates) }
    $9 == "timeout" && $10 == "still" { lost++; losts = add(losts) }
    $11 > 0 { cut++; cuts = add(cuts) }
    END {
      if (late > 1 && !auto) print "  Proposal: SESSION_TIMEOUT=" limit * 1.5 ", now " limit ". It ran out of time while it was getting on: " lates
      if (lost > 1) print "  Proposal: smaller steps, or another model for this phase. It ran out of time and had nothing to show: " losts
      if (cut > 1) print "  Proposal: a limit for thinking in the model server, or a higher output limit. Replies were cut off: " cuts
    }'
}
