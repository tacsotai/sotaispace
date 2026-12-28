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

# show_sessions: for the developer, what the latest sessions of each model show, and
# which settings they speak for. It changes nothing.
show_sessions() {
  local m p id rows mode health cmd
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
  done <<< "$(cut -f 3,6 "$SESSIONS" | sort -u)"
}

# propose <phase>: what the records of the model $m on standard input, oldest first, speak for. One
# session may be chance, so it takes two.
propose() {
  awk -F '\t' -v limit="$(session_limit)" '
    function add(list) { return list (list ? ", " : "") $5 " #" $7 " session " $8 }
    $9 == "timeout" && $10 == "moved" { late++; lates = add(lates) }
    $9 == "timeout" && $10 == "still" { lost++; losts = add(losts) }
    $11 > 0 { cut++; cuts = add(cuts) }
    END {
      if (late > 1) print "  Proposal: SESSION_TIMEOUT=" limit * 1.5 ", now " limit ". It ran out of time while it was getting on: " lates
      if (lost > 1) print "  Proposal: smaller steps, or another model for this phase. It ran out of time and had nothing to show: " losts
      if (cut > 1) print "  Proposal: a limit for thinking in the model server, or a higher output limit. Replies were cut off: " cuts
    }'
}
