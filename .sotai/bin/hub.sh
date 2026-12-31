#!/usr/bin/env bash
# Simple commands for the Git service, the same for each one, so that a small model
# does not have to remember gh or glab. run.sh puts the list for the phase into the
# prompt. Merging and approving are left out on purpose: only the developer does that.
#   hub.sh help [inception|helpers|part|construction|operation]
# A part is a construction issue on the branch of its inception issue.
set -uo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
me="$SOTAI/bin/hub.sh"
# shellcheck source=parts.sh
source "$SOTAI/bin/parts.sh"
fail() { echo "ERROR: $*" >&2; exit 1; }

help() {
  echo "$me issue <number>                  read an issue and all its comments"
  echo "$me issues                          list the open issues"
  echo "$me pr <number>                     read a pull request, its reviews, and all its comments"
  echo "Add the folder of another project to read there, such as: $me issue 3 other-project"
  case "${1:-all}" in inception|all)
    echo "$me ask <number> <file>             ask the developer to decide the open basic choices. Then stop"
    echo "$me create-issue \"<title>\" <file>   check the text in the file, and create a construction issue from it"
    echo "$me end-inception <number> <file>   post the closing comment on the inception issue" ;;
  esac
  case "${1:-all}" in helpers|all)
    echo "$me share-parts                     let a helper write drafts of the parts in parts/. Before that, read $SOTAI/helpers.md"
    echo "$me next-part                       which part to work on next, and its draft if there is one" ;;
  esac
  case "${1:-all}" in operation|all)
    echo "$me report-issue \"<title>\" <file>   create an issue about a problem in production, for the developer to label" ;;
  esac
  case "${1:-all}" in part)
    echo "$me gitignore                       add what tools create in this project to its .gitignore" ;;
  esac
  case "${1:-all}" in part|all)
    echo "$me built <file>                    say that this construction issue is built. The file holds the comment for it" ;;
  esac
  case "${1:-all}" in construction|all)
    echo "$me open-pr \"<title>\" <file>        open the pull request of your branch, or update its title and description"
    echo "$me answer <file>                   answer the developer on the pull request of your branch"
    echo "$me finish <file>                   say that all work is done. The file holds one plain sentence for the developer"
    echo "$me gitignore                       add what tools create in this project to its .gitignore"
    echo "$me checks                          wait for the checks of that pull request"
    echo "$me draft                           turn that pull request into a draft"
    echo "$me ready                           mark it ready" ;;
  esac
  case "${1:-all}" in inception|part|construction|all)
    echo "$me correct-issue <number> <file>   replace the text of a construction issue that sotaispace wrote. The file holds the whole new text" ;;
  esac
  case "${1:-all}" in inception|part|construction|operation|all)
    echo "$me comment <number> <file>         comment on an issue" ;;
  esac
  echo "<file> is a file you wrote before, with the text in Markdown. Never put the text itself on the command line."
}

# number <text>: accept 3 and #3
number() {
  local n="${1#\#}"
  case "$n" in ''|*[!0-9]*) fail "\"$1\" is not a number. Use: $usage" ;; esac
  echo "$n"
}
text_file() { [ -f "$1" ] && [ -s "$1" ] || fail "there is no text in the file \"$1\". Write it first. Use: $usage"; }
need() { [ "$1" -ge "$2" ] && [ "$1" -le "$3" ] || fail "wrong number of arguments. Use: $usage"; }

# connect [project folder]: load the service of that project, or of this session's
connect() {
  dir="${SOTAI_DIR:-$PWD}"
  [ -z "${1:-}" ] || dir="$WORKSPACE/$(basename "$1")"
  [ -e "$dir/.git" ] || fail "there is no project in $dir."
  # shellcheck source=settings.sh
  source "$SOTAI/bin/settings.sh"
  find_remote "$dir" || fail "$dir is not on a known Git service."
  use_service && service_open || fail "could not reach $host/$slug. Try again later."
}

# with_line <file> <line>: the file's path, or a copy that also has the line
with_line() {
  if grep -qE -- "$2([^0-9]|\$)" "$1"; then echo "$1"; return; fi
  { cat "$1"; printf '\n\n%s\n' "$2"; } > "$tmp/text.new" && mv "$tmp/text.new" "$tmp/text" && echo "$tmp/text"
}

# with_closes <file>: the same with a line for each issue that merging closes: the one
# of the branch, and the construction issues built on it. One that is built together with
# its pull request has no comment that says so. run.sh wrote it down.
with_closes() {
  local file n parts
  file="$(with_line "$1" "Closes #$id")" || return 1
  parts="$(linked_issues "$id")" || return 1
  for n in $parts; do
    [ "$n" != "$(cat "${SOTAI_WORK:-}/only" 2>/dev/null)" ] || { file="$(with_line "$file" "Closes #$n")" || return 1; continue; }
    is_built "$n"
    case $? in 0) file="$(with_line "$file" "Closes #$n")" || return 1 ;; 2) return 1 ;; esac
  done
  echo "$file"
}

show_comments() {
  local when who place text
  echo
  if [ -z "$1" ]; then echo "## Comments: none"; return; fi
  echo "## Comments, oldest first"; echo
  while IFS='	' read -r when who place text; do
    comment_text "$when" "$who" "$place" "$text"; echo
  done <<< "$(printf '%s\n' "$1" | sort)"
}

# my_pr: the number of the open pull request of this session's branch
my_pr() {
  local n
  n="$(open_pr "$id")" || fail "could not look for the pull request. Try again later."
  [ -n "$n" ] || fail "$branch has no open pull request yet. Open one: $me open-pr \"<title>\" <file>"
  echo "$n"
}

# choices_settled: may construction issues be created? Not before choices.md says how
# each side was settled, as skills/basic-choices says. Outside a session nobody asks.
choices_settled() {
  local file="${SOTAI_WORK:-}/choices.md" rules="$SOTAI/skills/basic-choices/SKILL.md" side sides left=""
  [ -d "${SOTAI_WORK:-}" ] || return 0
  case "$(head -n 1 "$file" 2>/dev/null | tr -d '[:space:]')" in
    Kind:change) sides=Security ;;
    Kind:private|Kind:internal|Kind:public) sides="Users Business Marketing Legal Security Technology Architecture Infrastructure Operation" ;;
    *) fail "the issue was not created. The first line of $file must be \"Kind: change\", \"Kind: private\", \"Kind: internal\", or \"Kind: public\". Follow $rules first." ;;
  esac
  ! grep -qE '^[[:space:]]*- \[ \]' "$file" || fail "the issue was not created. A choice in $file is still open. Ask the developer: $me ask <number> <file>"
  for side in $sides; do
    grep -qE "^- \[[xX]\] $side:.*[[:alnum:]]" "$file" || left="$left $side"
  done
  [ -z "$left" ] || fail "the issue was not created. $file needs a line \"- [x] <side>: ...\" for each of these:$left. Follow $rules."
}

# parts_folder: set parts to the folder with the parts of this session's request
parts_folder() {
  parts="${SOTAI_WORK:-}/parts"
  [ -n "${SOTAI_WORK:-}" ] && [ -d "$parts" ] || fail "there is no folder $parts. Read $SOTAI/helpers.md."
}

command="${1:-help}"; [ $# -gt 0 ] && shift
usage="$(help | grep -F -- "$me $command " | sed 's/   .*//')"
tmp="$(mktemp -d)" || exit 1
trap 'rm -rf "$tmp"' EXIT

case "$command" in
  open-pr|answer|finish|checks|draft|ready|built)
    branch="${SOTAI_BRANCH:-$(git symbolic-ref --short -q HEAD)}"
    case "$branch" in sotai/*) id="${branch#sotai/}" ;; *) fail "this works only for the branch sotai/<issue number>." ;; esac
    issue="${SOTAI_ISSUE:-$id}"
    if [ "$command" = built ]; then [ "$issue" != "$id" ] || fail "this issue gets its own pull request. Use: $me open-pr \"<title>\" <file>"
    else [ "$issue" = "$id" ] || fail "other issues are built on this branch too, and the pull request comes after the last one. When #$issue is built, use: $me built <file>"; fi ;;
esac

case "$command" in
  help) help "$@" ;;
  issue)
    need $# 1 2; n="$(number "$1")" || exit 1; connect "${2:-}"
    title="$(issue_title "$n" 2>/dev/null)" && [ -n "$title" ] || fail "could not read issue #$n of $slug. Does it exist? Do not guess what it says."
    body="$(issue_body "$n")" && state="$(issue_state "$n")" && rows="$(issue_comments "$n")" \
      || fail "could not read all of issue #$n. This does not mean that there is nothing. Try again."
    printf '# Issue #%s of %s (%s): %s\n\n%s\n' "$n" "$slug" "$state" "$title" "$body"
    show_comments "$rows" ;;
  issues)
    need $# 0 1; connect "${1:-}"
    rows="$(open_issues)" || fail "could not read the issues of $slug. This does not mean that there are none. Try again."
    echo "${rows:-There are no open issues in $slug.}" ;;
  pr)
    need $# 1 2; n="$(number "$1")" || exit 1; connect "${2:-}"
    text="$(pr_text "$n" 2>/dev/null)" && [ -n "$text" ] || fail "could not read pull request $n of $slug. Does it exist? Do not guess what it says."
    rows="$(pr_comments "$n")" || fail "could not read the comments of pull request $n. This does not mean that there are none. Try again."
    printf '%s\n' "$text"
    show_comments "$rows" ;;
  comment)
    need $# 2 2; n="$(number "$1")" || exit 1; text_file "$2"; connect
    comment_file "$n" "$2" || fail "could not comment on issue #$n."
    echo "Commented on issue #$n." ;;
  ask)
    need $# 2 2; n="$(number "$1")" || exit 1; text_file "$2"; connect
    [ "$n" = "${SOTAI_ISSUE:-$n}" ] || fail "ask on the inception issue you work on, #$SOTAI_ISSUE."
    comment_file "$n" "$2" || fail "could not comment on issue #$n."
    if [ -d "${SOTAI_WORK:-}" ]; then
      echo "Basic choices have to be decided before anything is built. The last comment on the issue lists them. Details: $SOTAI_WORK/sources.md" > "$SOTAI_WORK/report.md"
      echo blocked > "$SOTAI_WORK/status"
    fi
    echo "Asked on issue #$n. Stop now. The work goes on when the developer approves again." ;;
  create-issue)
    need $# 2 2; text_file "$2"; choices_settled; connect
    bash "$SOTAI/bin/check.sh" draft "$2" || fail "the issue was not created. Fix every line that starts with error, then run this again."
    url="$(create_issue "$1" "$2" construction)" || fail "could not create the issue. Look with \"$me issues\" whether it exists before you try again."
    echo "$url"
    part_created "${SOTAI_WORK:-}/parts" "${url##*/}" ;;
  share-parts)
    need $# 0 0; parts_folder; connect
    [ ! -s "$parts/count" ] || [ -z "$(main_part "$parts")" ] || fail "the parts are shared already. Use: $me next-part"
    count=0
    while [ -s "$parts/$((count + 1)).md" ]; do
      count=$((count + 1))
      [ "$(wc -c < "$parts/$count.md")" -le 12000 ] || fail "nothing was shared. $parts/$count.md is too long for a helper. Keep only what this part needs, in 8000 bytes."
    done
    [ "$count" -ge 3 ] || fail "nothing was shared. $parts needs a file for each issue: 1.md, 2.md, 3.md, and so on. With fewer than three, write the issues without a helper."
    for f in "$parts"/[0-9]*.md; do
      n="$(basename "$f" .md)"
      case "$n" in *[!0-9]*) ;; *) [ "$n" -le "$count" ] || fail "nothing was shared. $parts/$((count + 1)).md is missing, or there is no text in it." ;; esac
    done
    # Who writes a draft has no tools, and cannot look up the right words any more.
    wrong=""; n=1
    while [ "$n" -le "$count" ]; do
      found="$(bash "$SOTAI/bin/check.sh" sources "$parts/$n.md" | grep '^error:')"
      [ -z "$found" ] || wrong="$wrong
$parts/$n.md
$found"
      n=$((n + 1))
    done
    [ -z "$wrong" ] || fail "nothing was shared. Correct the sources in these files, then run this again:$wrong"
    # The marks of an earlier split, when every part of it became an issue
    rm -f "${parts:?}"/*.owner "${parts:?}"/*.draft "${parts:?}"/*.final "${parts:?}"/*.issue "${parts:?}"/*.not-* "${parts:?}/times.tsv"
    { issue_title "$SOTAI_ISSUE" && echo && issue_body "$SOTAI_ISSUE"; } > "$parts/request.md" || fail "could not read issue #$SOTAI_ISSUE. Try again later."
    echo "$count" > "$parts/count.new" && mv "$parts/count.new" "$parts/count" || fail "could not write to $parts."
    echo "Shared $count parts. When you work one step at a time, stop now: sotaispace creates their issues. Otherwise take the first one: $me next-part" ;;
  next-part)
    need $# 0 0; parts_folder
    [ -s "$parts/count" ] || fail "no parts are shared yet. Read $SOTAI/helpers.md."
    n="$(main_part "$parts")" || { echo "Every part is an issue now. Go on with the next step of the plan."; exit 0; }
    # What a helper has not finished by now is taken from it: nobody waits.
    [ -s "$parts/$n.draft" ] || [ "$(owner "$parts" "$n")" = main ] || echo "main $(date +%s)" > "$parts/$n.owner"
    echo "Your part is $n of $(cat "$parts/count"): $parts/$n.md"
    if [ -s "$parts/$n.draft" ]; then echo "There is a draft. Its form and its quotes passed the check, but nobody has read it: $parts/$n.draft"
    else echo "There is no draft. Write it yourself."; fi
    list_parts "$parts" ;;
  report-issue)
    need $# 2 2; text_file "$2"; connect
    rows="$(open_issues)" || fail "could not read the issues of $slug, so nothing was created. Try again later."
    # A row is "#<number> <title> [<labels>]".
    n="$(printf '%s\n' "$rows" | TITLE="$1" perl -ne 'print "$1\n" if /^#(\d+) (.*) \[[^\]]*\]$/ && lc $2 eq lc $ENV{TITLE}' | head -n 1)"
    [ -z "$n" ] || fail "issue #$n has this title already. If there is something new, comment on it: $me comment $n <file>"
    create_issue "$1" "$2" || fail "could not create the issue. Look with \"$me issues\" whether it exists before you try again." ;;
  correct-issue)
    need $# 2 2; n="$(number "$1")" || exit 1; text_file "$2"; connect
    parent="${SOTAI_BRANCH#sotai/}"; parent="${parent:-${SOTAI_ISSUE:-}}"
    old="$(issue_body "$n")" && state="$(issue_state "$n")" || fail "could not read issue #$n. Try again later."
    # Not grep -q: it stops at the first match, and a long text in the pipe fails then.
    [ -n "$parent" ] && [ "$state" = open ] && printf '%s\n' "$old" | tr -d '\r' | grep -x "Inception: #$parent" >/dev/null \
      || fail "#$n is not an open construction issue of the inception issue you work on. Comment on it instead."
    grep -qx "Inception: #$parent" "$2" || fail "the text must keep the line: Inception: #$parent"
    bash "$SOTAI/bin/check.sh" draft "$2" || fail "the issue was not changed. Fix every line that starts with error, then run this again."
    update_issue "$n" "$2" || fail "could not change issue #$n."
    echo "Changed the text of issue #$n. Say in a comment what was wrong." ;;
  end-inception)
    need $# 2 2; n="$(number "$1")" || exit 1; text_file "$2"; connect
    comment_file "$n" "$(with_line "$2" '<!-- sotai:inception -->')" || fail "could not comment on issue #$n."
    echo "Posted the closing comment on issue #$n." ;;
  open-pr)
    need $# 2 2; text_file "$2"; connect
    pushed="$(git -C "$dir" ls-remote origin "refs/heads/$branch" | cut -f 1)"
    [ -n "$pushed" ] && [ "$pushed" = "$(git -C "$dir" rev-parse -q --verify "refs/heads/$branch")" ] \
      || fail "the commits of $branch are not pushed yet. First run: git push origin $branch"
    file="$(with_closes "$2")" || fail "could not read which issues are built. Try again later."
    n="$(open_pr "$id")" || fail "could not look for the pull request. Try again later."
    if [ -n "$n" ]; then update_pr "$n" "$1" "$file" || fail "could not update pull request $n."; echo "Updated pull request $n."
    else create_pr "$branch" "$1" "$file" || fail "could not open the pull request."; fi ;;
  built)
    need $# 1 1; text_file "$1"; connect
    left="$(left_behind "$dir" "$id")"
    [ -n "$(git -C "$dir" log --format=%s "origin/$default_branch..refs/heads/$branch" 2>/dev/null | grep -E "#$issue([^0-9]|\$)")" ] || left="$left
No commit on $branch names #$issue. Build it first. If nothing has to be built, say why in a comment, and end with the status blocked."
    [ -z "$left" ] || fail "the issue is not built yet. Do this, then run this again: $left"
    comment_file "$issue" "$(with_line "$1" '<!-- sotai:built -->')" || fail "could not comment on issue #$issue."
    if [ -d "${SOTAI_WORK:-}" ]; then cp "$1" "$SOTAI_WORK/report.md"; echo done > "$SOTAI_WORK/status"; fi
    echo "Issue #$issue is built. Stop now." ;;
  answer)
    need $# 1 1; text_file "$1"; connect; n="$(my_pr)" || exit 1
    left="$(left_behind "$dir" "$id")"
    [ -z "$left" ] || fail "nothing was posted. Do this first, then run this again: $left"
    comment_pr "$n" "$(with_line "$1" '<!-- sotai:answer -->')" || fail "could not comment on pull request $n."
    echo "Answered on pull request $n." ;;
  finish)
    need $# 1 1; text_file "$1"; connect; n="$(my_pr)" || exit 1
    work="${SOTAI_WORK:-}"; [ -d "$work" ] || fail "there is no work folder. This works only in a session of sotaispace."
    left="$(left_behind "$dir" "$id")"
    if [ -s "$work/change" ]; then
      answered "$work" "$id"
      case $? in
        1) left="$left
You have not answered the developer on the pull request. Run: $me answer <file>" ;;
        2) fail "could not read the pull request. Try again later." ;;
      esac
    fi
    url="$(ready_pr "$id")" || fail "could not read the pull request. Try again later."
    [ -n "$url" ] || left="$left
The pull request is a draft. Run: $me ready"
    [ -z "$left" ] || fail "the work is not finished yet. Do this, then run this again: $left"
    cp "$1" "$work/report.md" && echo done > "$work/status" || fail "could not write to $work."
    echo "Finished. Stop now." ;;
  gitignore)
    need $# 0 0; dir="${SOTAI_DIR:-$PWD}"
    # shellcheck source=files.sh
    source "$SOTAI/bin/files.sh"
    add_ignored "$dir" || fail "could not write to .gitignore." ;;
  checks) need $# 0 0; connect; n="$(my_pr)" || exit 1; pr_checks "$n" ;;
  draft|ready)
    need $# 0 0; connect; n="$(my_pr)" || exit 1
    if [ "$command" = draft ]; then draft_pr "$n"; else ready_pr_again "$n"; fi || fail "could not change pull request $n."
    echo "Pull request $n: $command." ;;
  *) echo "ERROR: there is no command \"$command\". These exist:" >&2; help >&2; exit 1 ;;
esac
