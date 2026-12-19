#!/usr/bin/env bash
# Put a project into the workspace: clone it and create the labels sotaispace uses.
#   add.sh <owner/repo>   a project on GitHub
#   add.sh <URL>          a project on any service, such as https://gitlab.com/group/repo
# A project that is already cloned only gets the missing labels.
set -euo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
[ $# -eq 1 ] || { echo "usage: $0 <owner/repo or URL>" >&2; exit 1; }
wanted="$1"
case "$wanted" in *:*) ;; *) wanted="https://github.com/$wanted" ;; esac
parse_remote "$wanted" \
  || { echo "Unknown Git service: $1 (name its server with git_service in .sotai/config.env)" >&2; exit 1; }
use_service
service_login
service_open || { echo "Cannot read $host/$slug" >&2; exit 1; }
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
