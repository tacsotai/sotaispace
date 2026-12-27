# Which Git service a project is on. Sourced through settings.sh.
# Everything a service does differently is in services/<name>.sh.
SERVICES=" github.com=github gitlab.com=gitlab "

# git_service <host> <name>: called from config.env for a server of your own.
git_service() {
  if [ $# -ne 2 ] || [ ! -f "$SOTAI/services/$2.sh" ]; then
    echo "config.env: wrong git_service line: git_service $*" >&2; exit 1
  fi
  SERVICES=" $1=$2$SERVICES"
}

# parse_remote <url>: set host, slug (owner/repo), and service
parse_remote() {
  local url="$1" ssh=0 pair
  case "$url" in
    https://*|http://*) url="${url#*://}"; host="${url%%/*}"; host="${host##*@}"; slug="${url#*/}" ;;
    ssh://*) url="${url#ssh://}"; host="${url%%/*}"; host="${host##*@}"; host="${host%%:*}"; slug="${url#*/}"; ssh=1 ;;
    *://*|/*|.*) return 1 ;;
    *:*) host="${url%%:*}"; host="${host##*@}"; slug="${url#*:}"; ssh=1 ;;
    *) return 1 ;;
  esac
  slug="${slug#/}"; slug="${slug%/}"; slug="${slug%.git}"
  case "$slug" in */*) ;; *) return 1 ;; esac
  # The host can be an alias from ~/.ssh/config.
  if [ "$ssh" = 1 ]; then
    host="$(ssh -G "$host" 2>/dev/null | awk '$1 == "hostname" { print $2; exit }')"
    case "$host" in ssh.github.com) host=github.com ;; altssh.gitlab.com) host=gitlab.com ;; esac
  fi
  for pair in $SERVICES; do
    [ "${pair%%=*}" = "$host" ] && { service="${pair#*=}"; return 0; }
  done
  return 1
}

# find_remote <folder>: parse its origin, as written or with git's url.insteadOf applied
find_remote() {
  parse_remote "$(git -C "$1" config --get remote.origin.url)" \
    || parse_remote "$(git -C "$1" remote get-url origin 2>/dev/null)"
}

# newer_approval <opened> <approvals>: print the last of the approval times, oldest
# first, if it is later than the time the pull request was opened. Both are ISO 8601.
newer_approval() {
  local last
  last="$(printf '%s\n' "$2" | tail -n 1)"
  [[ "$last" > "$1" ]] && echo "$last"
  return 0
}

# answered <work folder> <number>: after a request for a change, is there an answer of
# the agent that was not there before? start_change in run.sh writes the file change.
# Fails with 2 when the Git service does not answer.
answered() {
  local url answers
  url="$(sed -n 2p "$1/change")"
  answers="$(pr_comments_with "${url##*/}" '<!-- sotai:answer -->')" || return 2
  [ -n "$(printf '%s\n' "$answers" | grep -vxF -f "$1/change")" ]
}

# is_built <number>: has the agent built this construction issue on the branch of its
# inception issue? Not when a review found problems after that. The IDs of comments grow.
# Fails with 2 when the Git service does not answer.
is_built() {
  local built redo
  built="$(comments_with "$1" '<!-- sotai:built -->')" || return 2
  [ -n "$built" ] || return 1
  redo="$(comments_with "$1" '<!-- sotai:redo -->')" || return 2
  [ "$(printf '%s\n' "$built" | sort -n | tail -n 1)" -gt "$(printf '%s\n' "${redo:-0}" | sort -n | tail -n 1)" ]
}

# left_behind <project folder> <number>: say what is not committed or not pushed yet
left_behind() {
  local here
  [ -z "$(git -C "$1" status --porcelain)" ] || echo "There are changes that are not committed. Commit them, or remove files that do not belong to the work."
  here="$(git -C "$1" rev-parse -q --verify "refs/heads/sotai/$2")" || return 0
  [ "$here" = "$(git -C "$1" ls-remote origin "refs/heads/sotai/$2" | cut -f 1)" ] \
    || echo "There are commits that are not pushed. Run: git push origin sotai/$2"
}

# comment_text <time> <author> <place> <text in base64>: one line of pr_comments or
# issue_comments, to read
comment_text() {
  local place=""
  [ "$3" = - ] || place=", on $3"
  printf '### %s, %s%s\n\n%s\n' "$2" "$1" "$place" "$(printf '%s' "$4" | base64 --decode | tr -d '\r')"
}

# use_service: load the functions for the host and service that parse_remote found
use_service() {
  local tool
  # shellcheck source=/dev/null
  source "$SOTAI/services/$service.sh"
  for tool in $(service_tools); do
    command -v "$tool" >/dev/null || { echo "Missing command for $host: $tool" >&2; return 1; }
  done
}
