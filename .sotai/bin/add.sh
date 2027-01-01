#!/usr/bin/env bash
# Put a project into the workspace: clone it and create the labels sotaispace uses.
#   add.sh <owner/repo>   a project on GitHub
#   add.sh <URL>          a project on any service, such as https://gitlab.com/group/repo
#   add.sh <URL> forgejo  the first project on a server of your own, or gitlab. This adds
#                         the server to config.env.
# A project that is already cloned only gets the missing labels.
set -euo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
[ $# -eq 1 ] || [ $# -eq 2 ] || { echo "usage: $0 <owner/repo or URL> [<service>]" >&2; exit 1; }
wanted="$1"; new_server=""
case "$wanted" in *:*) ;; *) wanted="https://github.com/$wanted" ;; esac
if [ $# -eq 2 ] && ! parse_remote "$wanted"; then
  [[ "$wanted" =~ ^https?://[A-Za-z0-9.:-]+/ ]] || { echo "Give the address of the project with https:// or http://: $1" >&2; exit 1; }
  [[ "$2" =~ ^[a-z]+$ ]] && [ -f "$SOTAI/services/$2.sh" ] || { echo "Unknown Git service: $2" >&2; exit 1; }
  [ -f "$SOTAI/config.env" ] || { echo "Run .sotai/bin/install.sh first." >&2; exit 1; }
  new_server="$(printf '%s' "$wanted" | cut -d / -f 1-3)"
  git_service "$new_server" "$2"
fi
parse_remote "$wanted" \
  || { echo "Unknown Git service: $1. For a server of your own, say which one it is: $0 $1 forgejo (or gitlab)" >&2; exit 1; }
[ $# -eq 1 ] || [ "$service" = "$2" ] || { echo "config.env names $host as $service, not $2" >&2; exit 1; }
use_service
service_login
service_open || { echo "Cannot read $host/$slug" >&2; exit 1; }
if [ -n "$new_server" ]; then
  printf '\ngit_service %s %s\n' "$new_server" "$service" >> "$SOTAI/config.env"
  case "$new_server" in http://*) echo "Note: the connection to $host is not encrypted. Use it only in a network you trust." ;; esac
fi
dir="$WORKSPACE/$(basename "$slug")"

if [ ! -e "$dir" ]; then
  service_clone "$dir"
else
  lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }
  want="$host/$slug"
  found="$(find_remote "$dir" && echo "$host/$slug")" || found="something else"
  [ "$(lower "$found")" = "$(lower "$want")" ] || { echo "$dir already holds $found" >&2; exit 1; }
fi

existing="$(list_labels)"
label() { echo "$existing" | grep -qix "$1" || create_label "$@"; }
label inception    1D76DB "sotaispace: investigate and split into construction issues"
label construction FBCA04 "sotaispace: build, test, and open a pull request"
label approve      0E8A16 "sotaispace: go ahead with this issue"
[ -f "$dir/AGENTS.md" ] || echo "No AGENTS.md: the first inception will propose one."
echo "Ready: $dir"
