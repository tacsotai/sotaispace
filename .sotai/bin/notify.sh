# Notifications. Sourced through settings.sh.
NOTIFIERS=()

# notifier <command ...>: called from config.env, once for each way to notify.
# The command reads one line of text from its standard input.
notifier() {
  local line
  [ $# -gt 0 ] || { echo "config.env: notifier needs a command" >&2; exit 1; }
  printf -v line '%q ' "$@"
  NOTIFIERS[${#NOTIFIERS[@]}]="$line"
}

# The default notifier. Without a topic it does nothing.
ntfy() {
  [ -n "${NTFY_TOPIC:-}" ] || return 0
  curl -fsS --max-time 30 -o /dev/null --data-binary @- "${NTFY_SERVER:-https://ntfy.sh}/$NTFY_TOPIC"
}

# send <message>: through every notifier. One that fails does not stop the others.
send() {
  local i=0 failed=0
  while [ "$i" -lt "${#NOTIFIERS[@]}" ]; do
    printf '%s\n' "$1" | (eval "${NOTIFIERS[$i]}") >/dev/null || failed=1
    i=$((i + 1))
  done
  return "$failed"
}
