#!/usr/bin/env bash
# Put a project into the workspace: clone it and create the labels sotaispace uses.
#   add.sh <owner/repo>   a project on GitHub
#   add.sh <URL>          a project on any service, such as https://gitlab.com/group/repo
#   add.sh <folder>       a folder here with a README.md and no repository yet. It asks
#                         whether the README is finished and where the repository should
#                         be, and creates a private one
# The same happens to a clone that you put there yourself, at the next run.
set -euo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
[ $# -eq 1 ] || { echo "usage: $0 <owner/repo, URL, or folder>" >&2; exit 1; }

# new_repository <folder>: ask, and create the repository of a folder that has none
new_repository() {
  local name="$1" new="$WORKSPACE/$1" answer pair n=0 servers=()
  [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || { echo "Use only letters, digits, and . _ - in the name of the folder: $name" >&2; return 1; }
  [ -s "$new/README.md" ] || { echo "Write $name/README.md first." >&2; return 1; }
  [ -t 0 ] || { echo "Run this in a terminal: it asks you two questions." >&2; return 1; }
  printf 'Is %s/README.md finished? [y/N]: ' "$name"; read -r answer || return 1
  case "$answer" in y|Y|yes) ;; *) echo "Nothing is done. Run this again when it is."; return 1 ;; esac
  echo "Where should the repository be?"
  for pair in $SERVICES; do
    n=$((n + 1)); servers[$n]="${pair%%=*}"; echo "  $n  ${pair%%=*} (${pair#*=})"
  done
  printf 'Number, or the address of another server: '; read -r answer || return 1
  case "$answer" in
    http://*|https://*)
      parse_remote "${answer%/}/x/x" || { recognize "$answer/" && parse_remote "${answer%/}/x/x"; } \
        || { echo "No GitLab or Forgejo there: $answer" >&2; return 1; } ;;
    *) [[ "$answer" =~ ^[1-9][0-9]?$ ]] && [ "$answer" -le "$n" ] || { echo "Answer with one of the numbers." >&2; return 1; }
       known_host "${servers[$answer]}" ;;
  esac
  use_service && service_login || return 1
  { git -C "$new" init -q && git -C "$new" symbolic-ref HEAD refs/heads/main \
      && git -C "$new" add README.md && git -C "$new" commit -q -m "Add README.md" && service_create "$new"; } \
    || { rm -rf "$new/.git"; echo "Could not create the repository $name on $host. The folder is as it was." >&2; return 1; }
  git -C "$new" push -q -u origin main || { echo "The repository is there, but the push failed. Run: git -C $new push -u origin main" >&2; return 1; }
  [ -z "$(git -C "$new" status --porcelain)" ] || echo "Only README.md is in the repository. Commit your other files, or sotaispace will not work in this folder."
  wanted="$(git -C "$new" config --get remote.origin.url)"
}

wanted="$1"
case "$1" in
  */*|*:*) ;;
  *) [ -d "$WORKSPACE/$1" ] || { echo "No such folder: $WORKSPACE/$1" >&2; exit 1; }
     if [ -e "$WORKSPACE/$1/.git" ]; then wanted="$(git -C "$WORKSPACE/$1" config --get remote.origin.url)"
     else new_repository "$1" || exit 1; fi ;;
esac
case "$wanted" in *:*) ;; *) wanted="https://github.com/$wanted" ;; esac
parse_remote "$wanted" || { recognize "$wanted" && parse_remote "$wanted"; } \
  || { echo "Unknown Git service: $1 (name its server with git_service in $SOTAI/config.env)" >&2; exit 1; }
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

create_labels
[ -f "$dir/AGENTS.md" ] || echo "No AGENTS.md: the first inception will propose one."
echo "Ready: $dir"
