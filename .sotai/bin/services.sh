# Which Git service a project is on. Sourced through settings.sh.
# Everything a service does differently is in services/<name>.sh.
SERVICES=" github.com=github gitlab.com=gitlab "
PLAIN_HTTP=" "

# git_service <host> <name>: called from config.env for a server of your own. The host
# can have a port. Only http:// in front of it allows a connection without encryption.
git_service() {
  local server="${1:-}"
  server="${server#http://}"; server="${server#https://}"; server="${server%/}"
  case "$server" in ''|*/*|*[[:space:]=]*) server="" ;; esac
  if [ $# -ne 2 ] || [ -z "$server" ] || [ ! -f "$SOTAI/services/$2.sh" ]; then
    echo "config.env: wrong git_service line: git_service $*" >&2; exit 1
  fi
  SERVICES=" $server=$2$SERVICES"
  case "$1" in http://*) PLAIN_HTTP="$PLAIN_HTTP$server " ;; esac
}

# known_host <name> [ssh]: set host and service from the servers in config.env. An SSH
# address has a port of its own, so there only the name of the server has to match.
known_host() {
  local pair
  for pair in $SERVICES; do
    [ "${pair%%=*}" = "$1" ] && { host="$1"; service="${pair#*=}"; return 0; }
  done
  [ "${2:-}" = ssh ] || return 1
  for pair in $SERVICES; do
    pair="${pair%%=*} ${pair#*=}"
    [ "${pair%%[: ]*}" = "$1" ] && { host="${pair% *}"; service="${pair#* }"; return 0; }
  done
  return 1
}

# parse_remote <url>: set host, slug (owner/repo), and service
parse_remote() {
  local url="$1" ssh=0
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
    known_host "$host" ssh && return 0
    host="$(ssh -G "$host" 2>/dev/null | awk '$1 == "hostname" { print $2; exit }')"
    case "$host" in ssh.github.com) host=github.com ;; altssh.gitlab.com) host=gitlab.com ;; esac
    known_host "$host" ssh; return
  fi
  known_host "$host"
}

# find_remote <folder>: parse its origin, as written or with git's url.insteadOf applied
find_remote() {
  parse_remote "$(git -C "$1" config --get remote.origin.url)" \
    || parse_remote "$(git -C "$1" remote get-url origin 2>/dev/null)"
}

# recognize <url>: ask an unknown server which service it is, and name it in config.env.
# It gets no password or token. Fails when it is none of those that can be recognized.
recognize() {
  local url="$1" at="" name="" answer
  case "$url" in
    https://*|http://*) at="$(printf '%s' "$url" | cut -d / -f 1-3)"; at="${at%%://*}://${at##*[/@]}" ;;
    ssh://*) at="${url#ssh://}"; at="${at%%/*}"; at="${at##*@}"; at="https://${at%%:*}" ;;
    *://*|/*|.*) return 1 ;;
    *:*) at="${url%%:*}"; at="https://${at##*@}" ;;
  esac
  [[ "$at" =~ ^https?://[A-Za-z0-9.:-]+$ ]] || return 1
  answer="$(curl -s --max-time 5 "$at/api/forgejo/v1/version" 2>/dev/null)"
  case "$answer" in '{'*'"version"'*|'{'*'signed in user'*) name=forgejo ;; esac
  if [ -z "$name" ]; then
    answer="$(curl -s --max-time 5 "$at/api/v4/version" 2>/dev/null)"
    case "$answer" in '{'*'"version"'*|'{'*'401 Unauthorized'*) name=gitlab ;; esac
  fi
  [ -n "$name" ] || return 1
  git_service "$at" "$name"
  [ "${DRY:-0}" = 1 ] || [ ! -f "$SOTAI/config.env" ] || printf '\ngit_service %s %s\n' "$at" "$name" >> "$SOTAI/config.env"
}

# create_labels: create those that sotaispace uses and the project does not have
create_labels() {
  local existing
  existing="$(list_labels)" || return 1
  missing_label() { printf '%s\n' "$existing" | grep -qix "$1" || create_label "$@"; }
  missing_label inception    1D76DB "sotaispace: investigate and split into construction issues" \
    && missing_label construction FBCA04 "sotaispace: build, test, and open a pull request" \
    && missing_label approve      0E8A16 "sotaispace: go ahead with this issue"
}

# newer_approval <time> <approved>: print when the issue was approved, if that is later
# than the first time. Both are ISO 8601.
newer_approval() {
  [[ "$2" > "$1" ]] && echo "$2"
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
# inception issue? Fails with 2 when the Git service does not answer.
is_built() {
  local built
  built="$(comments_with "$1" '<!-- sotai:built -->')" || return 2
  [ -n "$built" ]
}

# left_behind <project folder> <number>: say what is not committed or not pushed yet
left_behind() {
  local here
  uncommitted "$1"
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
