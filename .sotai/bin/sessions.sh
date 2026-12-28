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
