#!/usr/bin/env bash
# One run: inception, construction, and operation for every project.
#   run.sh [--dry-run] [project ...]
#   run.sh --scheduled
#   run.sh --results | --sessions
# Without project names, it goes through every git repository in the workspace.
# Every model works at the same time as the others, on another project: a project has
# one clone and one staging environment, so only one task goes on there. The run ends
# when no model finds anything to do.
# The developer approves an inception issue. Its construction issues are then built one
# after the other on one branch, sotai/<inception issue>, and end in one pull request.
# A construction issue that is approved by itself gets its own branch and pull request.
# With --scheduled, work that stopped with an error rests for an hour; schedule.sh uses this.
# With --results, it only prints the success rate of each model, and with --sessions how
# long its sessions take and how they end.
# All state lives on the issues and pull requests, so it can be stopped and started at any time.
set -uo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
DRY=0; SCHEDULED=0; SHOW=0
case "${1:-}" in
  --dry-run) DRY=1; shift ;;
  --scheduled) SCHEDULED=1; shift ;;
  --results) SHOW=results; shift ;;
  --sessions) SHOW=sessions; shift ;;
esac

[ -f "$SOTAI/config.env" ] || { echo "Run .sotai/bin/install.sh first." >&2; exit 1; }
# The PATH at install time: launchd, systemd, and SSH start with a bare one.
# shellcheck source=/dev/null
[ -f "$SOTAI/path.env" ] && source "$SOTAI/path.env"
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"
# shellcheck source=results.sh
source "$SOTAI/bin/results.sh"
# shellcheck source=sessions.sh
source "$SOTAI/bin/sessions.sh"
# shellcheck source=speed.sh
source "$SOTAI/bin/speed.sh"
# shellcheck source=parts.sh
source "$SOTAI/bin/parts.sh"
check_models || exit 1
# Dates in logs and reports follow the schedule's time zone.
[ -n "${TIMEZONE:-}" ] && export TZ="$TIMEZONE"
[ "$SHOW" = 0 ] || { "show_$SHOW"; exit; }
STRONG_MODEL="${STRONG_MODEL:-}"
REVIEW_HOURS="${REVIEW_HOURS:-}"

MARKER='<!-- sotai:inception -->'
ANSWER='<!-- sotai:answer -->'
REVIEW='<!-- sotai:review -->'
lane=""; session=""

log() { echo "[$(date '+%F %T')] ${lane:+$lane: }$*"; }
notify() {
  log "notify: $1"
  [ "$DRY" = 1 ] || send "$1" || log "notification failed"
}

# notify_daily <message>: for what stays true until somebody acts. Frequent runs
# would repeat it, so send the same message only once a day.
notify_daily() {
  local line kept
  line="$(date +%F) $1"
  if grep -qxF -- "$line" "$SOTAI/.notified" 2>/dev/null; then log "already notified today: $1"; return; fi
  if [ "$DRY" = 0 ]; then
    kept="$(grep "^$(date +%F) " "$SOTAI/.notified" 2>/dev/null)"
    printf '%s\n' ${kept:+"$kept"} "$line" > "$SOTAI/.notified"
  fi
  notify "$1"
}

# tell_once <folder> <message>: about a folder that cannot be a project as it is. It may
# be there on purpose, so say it only once.
tell_once() {
  local told="$SOTAI/work/$1/told"
  log "skipped $1: $2"
  [ "$DRY" = 0 ] && ! grep -qxF -- "$2" "$told" 2>/dev/null || return 0
  mkdir -p "$SOTAI/work/$1" && printf '%s\n' "$2" >> "$told"
  notify "$1: $2"
}

# One run at a time. A lock left behind by a dead process is taken over.
LOCK="$SOTAI/.lock"
while ! mkdir "$LOCK" 2>/dev/null; do
  if kill -0 "$(cat "$LOCK/pid" 2>/dev/null)" 2>/dev/null; then
    log "already running"; exit 0
  fi
  rm -rf "$LOCK"
done
echo $$ > "$LOCK/pid"
trap 'rm -rf "$LOCK"' EXIT
mkdir -p "$LOCK/projects" "$LOCK/wanted" "$LOCK/idle" "$LOCK/doing"
echo 0 > "$LOCK/news"
# Keep a Mac from idle sleep during the run. Closing the lid still puts it to sleep.
# In a subshell of its own, or the last wait would wait for it too.
if [ "$DRY" = 0 ] && command -v caffeinate >/dev/null; then (caffeinate -i -w $$ >/dev/null 2>&1 &); fi

# approved <phase>: numbers of the approved open issues, oldest first
approved() {
  local out n
  out="$(approved_issues "$1")" || return 1
  for n in $(printf '%s\n' "$out" | sort -n); do used_up "$n" || echo "$n"; done
}

# used_up <number>: did work on this approval end already? The list of a Git service
# can still name an issue for a while after its label was removed. unapprove keeps the
# time of the last approval in the file. When the service does not say when the issue
# was approved, it waits for the next look.
used_up() {
  local file="$SOTAI/work/$name/approval-$1" at
  [ -s "$file" ] || return 1
  at="$(approved_at "$1")" || return 0
  [ -z "$(newer_approval "$(cat "$file")" "$at")" ]
}

# inception_done <number>: has the agent posted its closing comment?
inception_done() {
  local out
  out="$(comments_with "$1" "$MARKER")" || return 2
  [ -n "$out" ]
}

# parent_of <number>: the inception issue that a construction issue names, if any
parent_of() {
  local body
  body="$(issue_body "$1")" || return 1
  printf '%s\n' "$body" | tr -d '\r' | sed -n 's/^Inception: #\([0-9][0-9]*\).*/\1/p' | head -n 1
}

# waiting_for <number> [built ...]: open issues named in its "Depends on:" line, except
# those built on the same branch. Also when the line is bold: overlooking one would
# start the work too early
waiting_for() {
  local deps dep state
  deps="$(issue_body "$1")" || return 1; shift
  deps="$(echo "$deps" | grep -iE '^[^[:alnum:]]*Depends on[^[:alnum:]]*:' | grep -oE '#[0-9]+' | tr -d '#')"
  for dep in $deps; do
    case " $* " in *" $dep "*) continue ;; esac
    state="$(issue_state "$dep")" || return 1
    [ "$state" = closed ] || printf '#%s ' "$dep"
  done
}

# prepare: bring the clone up to date, without touching a developer's own work.
# A session that was cut off can leave the clone on its sotai/ branch. Put its
# leftovers aside and go back to the default branch.
prepare() {
  local current aside="$LOCK/aside-$name"
  [ "$DRY" = 1 ] && return 0
  # What tools create, and secrets, are no reason to stop, and stay where they are.
  ignored_names "$dir" secrets > "$aside"
  current="$(git -C "$dir" symbolic-ref --short -q HEAD)"
  case "$current" in
    sotai/*)
      if [ -n "$(git_without "$dir" "$aside" status --porcelain)" ]; then
        log "$slug: stashing what was left on $current"
        git_without "$dir" "$aside" stash push -q -u -m "sotaispace: left on $current" || return 1
      fi
      git -C "$dir" switch -q "$default_branch" || return 1
      ;;
    "$default_branch") ;;
    *) return 1 ;;
  esac
  [ -z "$(git_without "$dir" "$aside" status --porcelain)" ] || return 1
  # Another model may be fetching at this moment.
  git -C "$dir" pull -q --ff-only || { sleep 5; git -C "$dir" pull -q --ff-only; }
}

# collect_comments <pull request number>: write what the developer asked for to
# comments.md, oldest first. What an answer of the agent already follows goes to
# comments.old.md. Small models overlook comments when they have to search for them.
collect_comments() {
  local rows when who place text entry new="" old=""
  rows="$(pr_comments "$1")" || return 1
  while IFS='	' read -r when who place text; do
    [ -n "$text" ] || continue
    entry="$(comment_text "$when" "$who" "$place" "$text")

"
    case "$entry" in
      *"$ANSWER"*) old="$old$new$entry"; new="" ;;
      *) new="$new$entry" ;;
    esac
  done <<< "$(printf '%s\n' "$rows" | sort)"
  printf '%s' "${new:-There is no new comment. Compare the pull request with the issue, and fix what is missing.
}" > "$work/comments.md"
  printf '%s' "$old" > "$work/comments.old.md"
}

# The file delivered says who handed in the work in this folder: the time, the model,
# and the URL. For a construction issue on the branch of its inception issue, the fourth
# line is "part <inception issue>", and nobody checks it by itself. For the pull request of an inception issue, the
# lines from the fourth on are the results it stands for: "<issue> <model> <time>".

# results_in <delivered file> <issue>: those results, also when there is only one
results_in() {
  local rows
  rows="$(sed '1,3d' "$1" | grep '^[0-9]')"
  echo "${rows:-$2 $(sed -n 2p "$1") $(sed -n 1p "$1")}"
}

# judged <pass|fail> <work folder>: the developer's own verdict on what was handed in.
# It replaces the one of the review. A request for a change fails the issues in which
# the review found problems. When that is not known, one request must not count against
# every issue, so each model fails once. The other results wait in the file kept, until
# the changed pull request is merged.
judged() {
  local at="${2##*/}" mine="$2/delivered-$lane" kind id issue who when bad seen=" "
  # Two models may notice at the same moment. Only one can move the file.
  mv "$2/delivered" "$mine" 2>/dev/null || return 0
  kind="${at%-*}"; id="${at##*-}"; bad=" $(cat "$2/failed" 2>/dev/null | tr '\n' ' ')"
  rm -f "$2/kept"
  while read -r issue who when; do
    if [ "$1" = pass ]; then record "$when" "$who" "$kind" "$issue" pass developer "$id"; continue; fi
    case "$bad" in *" $issue "*) ;; *) [ "$issue" = "$id" ] || echo "$issue $who $when" >> "$2/kept" ;; esac
    if [ -n "${bad// /}" ]; then
      case "$bad" in *" $issue "*) record "$when" "$who" "$kind" "$issue" fail developer "$id" ;; esac
    else
      case "$seen" in *" $who "*) continue ;; esac
      seen="$seen$who "; record "$(sed -n 1p "$mine")" "$who" "$kind" "$id" fail developer
    fi
  done <<< "$(results_in "$mine" "$id")"
  rm -f "$mine" "$2/failed"
}

# start_change <number>: did the developer approve the issue again to have its open
# pull request changed? The plan of the first round, with every step checked, would
# then pass for finished work, so put it aside. Do this once for each approval: a run
# that was cut off continues with its own plan. The file change keeps, line by line,
# the time of the approval, the pull request, its last commit, and the answers on it.
start_change() {
  local approved url
  approved="$(change_request "$1")" || return 1
  if [ -z "$approved" ] || [ "$(head -n 1 "$work/change" 2>/dev/null)" = "$approved" ]; then
    # Continuing, but the developer may have added a comment.
    [ -s "$work/change" ] || return 0
    url="$(sed -n 2p "$work/change")"
    collect_comments "${url##*/}"; return
  fi
  url="$(ready_pr "$1" | head -n 1)" && [ -n "$url" ] || return 1
  new_change "$1" "$url" "$approved" || return 1
  log "$slug: the developer asked for a change of $url"
  judged fail "$work"
  rm -f "$work/rounds" "$work/correcting"
}

# new_change <number> <pull request> <first line>: start a new plan for a change
new_change() {
  local head answers
  head="$(git -C "$dir" rev-parse -q --verify "refs/remotes/origin/sotai/$1")" || return 1
  answers="$(pr_comments_with "${2##*/}" "$ANSWER")" || return 1
  collect_comments "${2##*/}" || return 1
  if [ -e "$work/plan.md" ]; then mv "$work/plan.md" "$work/plan.old.md" || return 1; fi
  rm -f "$work/stuck" "$work/review.md"
  printf '%s\n' "$3" "$2" "$head" ${answers:+"$answers"} > "$work/change"
}

# size_rule: how large a construction issue may be. A large one needs models that handle
# an issue in one session, and any of them may get it.
size_rule() {
  local w v lines="${ONE_ISSUE_LINES:-1000}"
  for w in $CONSTRUCTION_MODELS; do
    v="MODEL_MODE_$w"; [ "${!v}" = whole ] || lines=0
  done
  if [ "$lines" = 0 ]; then echo "One session can build only a little here. Split the request into small construction issues."
  else echo "One session can build about $lines lines, code, tests, and documents together. When the whole request fits in that, create one construction issue for all of it."; fi
}

# notes_rule: how to answer one question of a review, so that a session that is cut off
# leaves what it found. A long conversation is shortened as well, and forgets it.
notes_rule() {
  echo "After each thing you try, add a line below the question at once: what you tried and what came out. Lines that are there already come from an earlier session: do not try those things again. When you tried what matters most, or after $(($(first_limit) / 120)) minutes at the latest, make the line \"- [x]\", with the finding and what you did not try. Do not check lines with [x] again."
}

# step_rule <phase>: how much of the plan this session does. A review that was cut off
# goes on with one question for each session, whatever the size is.
step_rule() {
  local size; size="$(work_size "$1")"
  if grep -qE '^[[:space:]]*- \[ \]' "$work/review.md" 2>/dev/null && { [ "$size" = small ] || was_cut_off "$1" "$id"; }; then
    echo "A review is under way. Answer only the first open line in $work/review.md. $(notes_rule) Then stop. Mark the review done in plan.md only when no line is open."
    return
  fi
  case "$size" in
    small) echo "Do one step in this session, then stop. This machine is slow, so keep steps small: one that reads or writes several files, or checks several things, is too large. Replace it with smaller ones first. A step that reviews begins with $work/review.md, one open line for each question. Write that file, answer only its first line in it, and stop. The next sessions answer the others." ;;
    large) echo "This machine is fast enough for more than one step. When a step is done, confirmed, committed, and marked, go on with the next one, up to three in this session. Do not review work you did in this session: leave that to the next one." ;;
    *) echo "Do one step in this session, then stop." ;;
  esac
}

# alone_rule <phase>: may a "whole" model start a subagent? A model with a health URL runs
# on a server that answers one session at a time. Two agents there lose their place at
# every reply. After a session that was cut off, its review goes on from the notes.
alone_rule() {
  if [ "$health" = - ]; then echo "You may start a subagent for a review."
  else echo "Start no subagent: the model server answers one session at a time, and two would take hours. Review yourself, with notes in review.md as the review rules say."; fi
  [ "$1" != final-check ] && was_cut_off "$1" "$id" && grep -qE '^[[:space:]]*- \[ \]' "$work/review.md" 2>/dev/null || return 0
  echo "An earlier session was cut off during the review. Go on with the open lines in $work/review.md, one after the other. $(notes_rule)"
}

# run_session <phase> <task>: one session of the model chosen with use_model
run_session() {
  local prompt asked why open="" ended_with commands="$1" part=0 limit i
  limit="$(session_limit "$1")"
  [ "$1" = construction ] && [ "$on" != "$id" ] && { part=1; commands=part; }
  prompt="Read $SOTAI/AGENTS.md and $SOTAI/$1.md, and follow them."
  # The pull request of a first round is open, but the agent did not say it is done.
  # With all rules again, a small model starts over and reads around for a long time.
  [ "$1" = construction ] && [ "$part" = 0 ] && [ ! -s "$work/change" ] && open="$(ready_pr "$id" | head -n 1)"
  if [ -n "$open" ]; then
    prompt="The pull request for this issue is open: $open
An earlier session did the work, but did not say that it is finished. Only that is left for you.
Look at $work/plan.md. If a step in it is not done, read $SOTAI/AGENTS.md and $SOTAI/construction.md, and do that step. Otherwise do not read the rules and do not start over: write one plain sentence for the developer to $work/summary.md, and run:
$SOTAI/bin/hub.sh finish $work/summary.md
It tells you if something is still missing."
  elif [ "$mode" = step ]; then prompt="$prompt
Work one step at a time, as $SOTAI/steps.md describes. $(step_rule "$1")"
  fi
  [ "$mode" != whole ] || prompt="$prompt
$(alone_rule "$1")"
  [ "$1" = inception ] && [ -s "$work/check.txt" ] && prompt="$prompt
The issues you created did not pass the check. Fix every error in $work/check.txt first, even if the plan is complete."
  [ "$1" = inception ] && prompt="$prompt
$(size_rule)"
  if [ "$1" = inception ] && has_helper; then
    echo "$m" > "$work/main"
    prompt="$prompt
A helper can write drafts of the construction issues while you work. When you split the request into three issues or more, read $SOTAI/helpers.md before the first draft, and follow it."
    commands="$commands helpers"
  fi
  if [ "$part" = 1 ]; then
    prompt="$prompt
This issue is one part of inception issue #$on. All its parts are built on the branch sotai/$on. Do section 1 and 2 of the construction rules for this issue only, then use the command built. Do not deploy, and open no pull request: that comes after the last part. Commit whenever something works, before you begin the next file. When commits or changed files are there already, an earlier session was cut off: run the tests, commit what works, and go on from there."
  elif [ "$1" = construction ] && [ -n "$only" ] && [ ! -s "$work/change" ] && [ -z "$open" ]; then
    # hub.sh reads the file only: the pull request has to close this issue too.
    echo "$only" > "$work/only"
    prompt="$prompt
This inception issue has one construction issue, #$only. Do all of it: sections 1 to 4 of the construction rules for #$only, from the code to the pull request, on the branch sotai/$on. Commit whenever something works, and push. When commits are there already, an earlier session was cut off: look at them, and go on from there."
  elif [ "$1" = construction ] && [ "$stack" = 1 ] && [ ! -s "$work/change" ] && [ -z "$open" ]; then
    prompt="$prompt
This is an inception issue. All its construction issues are built on the branch sotai/$on: $(echo $parts | sed 's/[0-9][0-9]*/#&/g'). Do not build them again. Read what was reported on each of them, then do sections 3 and 4 of the construction rules for all of them together: test the whole, and open one pull request."
  fi
  if [ "$1" = construction ] && [ -s "$work/change" ]; then
    # A long text would push the rules out of a small model's context.
    asked="It is in $work/comments.md. Read that file before anything else."
    why="The developer approved this issue again to have its pull request changed: $(sed -n 2p "$work/change")
This is everything the developer wrote there since your last answer, so do not search for comments."
    [ ! -e "$work/correcting" ] || why="The pull request was checked against the request, and serious problems were found: $(sed -n 2p "$work/change")
These are the findings, and everything the developer wrote there since your last answer, so do not search for comments."
    [ "$(wc -c < "$work/comments.md")" -le 8000 ] && asked="It is also in $work/comments.md:

<<<COMMENTS
$(cat "$work/comments.md")
COMMENTS>>>
"
    prompt="$prompt
$why $asked
Do what it asks. The plan must cover each point. What plan.old.md and agent.log describe was done before these comments, so it does not answer them.
When everything is pushed, answer on the pull request with the command answer. That ends the work."
  fi
  prompt="$prompt
This session is stopped at $(perl -MPOSIX=strftime -e 'print strftime("%H:%M", localtime(time + shift))' "$limit"), $((limit / 60)) minutes from now. What is not in a file or a commit by then is lost.

Phase: $1
Task: $2
Project: $slug, in $dir
Default branch: $default_branch
$([ "$1" != construction ] || echo "Your branch: sotai/$on")
Git service: $service on $host
Work folder: $work
Other projects in the workspace:
${others:-none}

Use these commands for issues and pull requests. They know the project and need no other options:
$(for i in $commands; do bash "$SOTAI/bin/hub.sh" help "$i"; done | awk '!seen[$0]++')"
  [ "$1" != final-check ] || prompt="$prompt

Begin with $work/review.md. It has one open line for each thing to check. Take the first open line, check only that, and write the answer into the file with your tools before you look at the next one: \"- [x]\", then the finding or what you tried, in a few words for each finding. A line with [x] is done: do not check it again. When no line is open, write $work/report.md and $work/status, and stop."
  # The hooks in hooks/ read these. The git settings hold for this session only.
  local branch="" project_git
  [ "$1" = construction ] && branch="sotai/$on"
  project_git="$(cd "$dir" && cd "$(git rev-parse --git-common-dir)" && pwd -P)" || return 1
  # git status and git add leave out what tools create.
  ignored_names "$dir" > "$work/gitignore"
  # In the background, so that a signal to stop reaches it at once.
  (export SOTAI SOTAI_DIR="$dir" SOTAI_PROJECT_GIT="$project_git" SOTAI_SLUG="$slug" SOTAI_SERVICE="$service" \
      SOTAI_BRANCH="$branch" SOTAI_ISSUE="$id" SOTAI_WORK="$work" SOTAI_MODE="$mode" \
      GENERATED_FILES="${GENERATED_FILES:-}" \
      GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$SOTAI/hooks/git" \
      GIT_CONFIG_KEY_1=core.excludesFile GIT_CONFIG_VALUE_1="$work/gitignore"
    cd "$dir" && exec perl "$SOTAI/bin/session.pl" \
    "$limit" "${cmd[@]}" "$prompt") </dev/null >>"$work/agent.log" 2>&1 &
  session=$!
  echo "$slug: $1 $id" > "$LOCK/doing/${lane:-model}"
  # Without the shell's own message about a session that a signal ended.
  { wait "$session"; ended_with=$?; } 2>/dev/null
  session=""; rm -f "$LOCK/doing/${lane:-model}"
  [ "$ended_with" != 142 ] || log "$slug: the session was stopped at its time limit of $((limit / 60)) minutes"
  return "$ended_with"
}

# has_helper: is there one that can write drafts for this inception issue, or did one
# begin? The parts it did not finish are waiting for the model then.
has_helper() {
  local h mode health cmd
  [ ! -s "$work/parts/count" ] || return 0
  for h in ${HELPERS:-}; do use_model "$h"; ! alive || return 0; done
  return 1
}

# progress: changes when there is a new commit, the checklist moves, or a review notes more
progress() {
  git -C "$dir" rev-parse -q --verify "refs/heads/sotai/$on"
  grep -E '^[[:space:]]*- \[[ xX]\]' "$work/plan.md" 2>/dev/null
  cat "$work/review.md" 2>/dev/null
}

# check_inception <number>: do its construction issues hold against the facts?
# The errors stay in check.txt for the next session, and the rest in checked.txt.
# Fails with 2 when the check could not run.
check_inception() {
  local rc
  SOTAI_DIR="$dir" bash "$SOTAI/bin/check.sh" inception "$1" > "$work/checked.txt" 2>&1; rc=$?
  rm -f "$work/check.txt"
  case "$rc" in
    0) rm -f "$work/unchecked" ;;
    1) grep '^error: ' "$work/checked.txt" > "$work/check.txt"
       log "$slug: $(grep -c . "$work/check.txt") errors in the issues of #$1" ;;
    *) log "$slug: could not check the issues of #$1: $(tail -n 1 "$work/checked.txt")"; rc=2 ;;
  esac
  return "$rc"
}

# changed <number>: after a request for a change, is there a new commit on the pull
# request, or a new answer? Merging the default branch into it is not a change. If
# there is neither, correct the report, which says the work is done.
# Fails with 2 when the Git service does not answer.
changed() {
  local url head
  [ -s "$work/change" ] || return 0
  url="$(sed -n 2p "$work/change")"; head="$(sed -n 3p "$work/change")"
  git -C "$dir" fetch -q || return 2
  [ -n "$(git -C "$dir" rev-list --no-merges "$head..refs/remotes/origin/sotai/$1" "^refs/remotes/origin/$default_branch")" ] && return 0
  answered "$work" "$1"
  case $? in 0) return 0 ;; 2) return 2 ;; esac
  log "$slug: the agent says #$1 is done, but nothing changed on $url"
  echo "The agent said it was done, but the pull request has no new commit and no answer to your comments." > "$work/report.md"
  return 1
}

# answered_and_pushed <number>: small models forget to write status. After a request
# for a change, the answer is the last thing to do, so it ends the work without it.
# Fails with 2 when the Git service does not answer.
answered_and_pushed() {
  [ -s "$work/change" ] || return 1
  [ -z "$(left_behind "$dir" "$1")" ] || return 1
  answered "$work" "$1" || return
  [ -n "$(ready_pr "$1")" ] || return 1
  [ -s "$work/report.md" ] || echo "The agent answered the comments on the pull request." > "$work/report.md"
  log "$slug: #$1 is answered and pushed, so it is done"
}

# finished <phase> <id> <status>: check the result itself, not only what the model says.
# Fails with 2 when that is not possible now.
finished() {
  case "$1" in
    inception) inception_done "$2" && check_inception "$2" ;;
    construction)
      if [ "$on" != "$2" ]; then
        is_built "$2" || return
        [ -z "$(left_behind "$dir" "$on")" ]; return
      fi
      if [ -z "$3" ]; then answered_and_pushed "$2"; return; fi
      [ "$3" = done ] && [ -n "$(ready_pr "$2")" ] && changed "$2" ;;
    operation) [ "$3" = done ] && [ -s "$work/report.md" ] ;;
  esac
}

# able <model> <phase> <id>: may this model do the task? Not when it got stuck on it.
# With a strong model to take over, also not when work on the issue failed too often,
# or when the model fails too much of this kind of work in this project.
able() {
  ! grep -qxF "$1" "$SOTAI/work/$name/$2-$3/stuck" 2>/dev/null || return 1
  [ -n "$STRONG_MODEL" ] && [ "$1" != "$STRONG_MODEL" ] && [ "$2" != operation ] || return 0
  [ "$(failures "$name" "$2" "$3")" -lt "${HAND_OVER_AFTER:-2}" ] && good_enough "$1" "$name" "$2"
}

# takers <phase> <id>: the models that may do the task now. The strong one comes in
# when none of the others may, not when they are only away or busy.
takers() {
  local w out=""
  for w in $(workers "$1"); do able "$w" "$1" "$2" && out="$out $w"; done
  [ -z "$out" ] && [ -n "$STRONG_MODEL" ] && able "$STRONG_MODEL" "$1" "$2" && out="$STRONG_MODEL"
  echo "$out"
}
takes() { case " $(takers "$2" "$3") " in *" $1 "*) return 0 ;; esac; return 1; }

# So many sessions a "whole" model gets for one issue when each is stopped at its limit
WHOLE_SESSIONS=5

# run_task <phase> <id> <task>: let the model $m try it, on the branch sotai/$on. Sets result:
#   done       the result exists
#   blocked    the model asked the developer for something, in a comment
#   handed     the model may not go on, and another one takes over
#   exhausted  every model got stuck
#   retry      the model was away or failed; see reason
run_task() {
  local phase="$1" id="$2" task="$3" steps n=0 stalls=0 before status rc gave_up=1 ended
  local size moved start end more=""
  work="$SOTAI/work/$name/$phase-$id"; result=retry; reason="dry run"
  log "$slug: $phase $id"
  [ "$DRY" = 1 ] && return
  mkdir -p "$work"; rm -f "$work/report.md" "$work/status" "$work/failed-$m"

  if [ "$phase" = inception ]; then
    # The closing comment alone does not end the phase: until the check has passed,
    # this file makes the next run continue.
    touch "$work/unchecked"; rm -f "$work/check.txt"
    finished inception "$id" ""; rc=$?
    case "$rc" in
      0) result=done; rm -f "$work/stuck"; return ;;
      2) reason="The Git service did not answer. "; return ;;
    esac
  fi

  if [ "$phase" = construction ] && [ "$on" = "$id" ]; then
    start_change "$id" || { reason="Could not read its pull request. "; return; }
    # The request for a change counts as a failure, and that may be one too many.
    takes "$m" "$phase" "$id" || { result=handed; return; }
  fi

  steps=1; [ "$mode" = step ] && steps="${MAX_STEPS:-30}"
  # Smaller pieces of the same work are more sessions.
  [ "$mode" != step ] || [ "$(work_size "$phase")" != small ] || steps=$((steps * 2))
  while [ "$n" -lt "$steps" ]; do
    # Before every session, not only the first: a model server may stop in between.
    if ! alive; then
      log "$m does not respond"
      reason="$m does not respond. "; return
    fi
    n=$((n + 1)); before="$(progress)"; rm -f "$work/status"
    echo "=== $(date '+%F %T') $m, session $n" >> "$work/agent.log"
    size="$(($(wc -c < "$work/agent.log")))"; start="$(date +%s)"
    [ "$phase" != inception ] || [ "$mode" != step ] || own_parts "$id"
    run_session "$phase" "$task"; rc=$?
    status="$(cat "$work/status" 2>/dev/null | tr -d '[:space:]')"
    finished "$phase" "$id" "$status"; ended=$?
    moved=moved; [ "$(progress)" = "$before" ] && moved=still
    case "$ended $status $rc" in
      0\ *) end=done ;;
      *\ blocked\ *|*\ stuck\ *) end="$status" ;;
      *\ 142) end=timeout ;;
      *\ 0) end=open ;;
      *) end=error ;;
    esac
    keep_session "$start" "$phase" "$id" "$n" "$end" "$moved" "$work/agent.log" "$size"
    [ "$ended" = 0 ] && { result=done; rm -f "$work/stuck"; return; }
    [ "$ended" = 2 ] && { reason="The Git service did not answer. "; return; }
    # A whole model gets one more session to fix what the check found.
    [ "$mode" = whole ] && [ "$phase" = inception ] && [ -s "$work/check.txt" ] && more="${more:-1}"
    # The same when it says a change is done that is not there, or forgets to say
    # that its pull request is finished.
    if [ "$mode" = whole ] && [ "$phase" = construction ]; then
      case "$status" in
        done) if [ -s "$work/change" ] || [ "$on" != "$id" ]; then more="${more:-1}"; fi ;;
        '') [ "$on" = "$id" ] && [ -n "$(ready_pr "$id")" ] && more="${more:-1}" ;;
      esac
    fi
    [ "$more" != 1 ] || { steps=$((n + 1)); more=used; }
    # Stopped at the time limit, it goes on from its commits and notes, as long as each
    # session gets further.
    if [ "$mode" = whole ] && [ "$rc" = 142 ] && [ "$n" -lt "$WHOLE_SESSIONS" ]; then steps=$((n + 1)); fi
    [ "$status" = blocked ] && { result=blocked; rm -f "$work/stuck"; return; }
    [ "$status" = stuck ] && break
    if [ "$rc" != 0 ]; then
      [ "$rc" = 142 ] || log "session $n ended with exit $rc"
      if ! alive; then reason="$m does not respond. "; return; fi
    fi
    if [ "$moved" = still ]; then stalls=$((stalls + 1)); else stalls=0; fi
    if [ "$stalls" -ge "${STALL_STEPS:-3}" ] || [ "$n" -ge "$steps" ]; then
      # A crash or a usage limit says nothing about the model, so it may try
      # again next time. One that keeps running into the time limit (142) is stuck.
      if [ "$rc" != 0 ] && [ "$rc" != 142 ]; then gave_up=0; fi
      break
    fi
  done

  if [ "$gave_up" = 0 ]; then
    reason="$m stopped with an error. "; touch "$work/failed-$m"; return
  fi
  log "$m is stuck"
  echo "$m" >> "$work/stuck"
  [ "$phase" = operation ] || record "$(date +%s)" "$m" "$phase" "$id" fail run
  if [ -n "$(takers "$phase" "$id")" ]; then result=handed
  else result=exhausted; rm -f "$work/stuck"; fi
}

# deliver <number> <URL>: keep who handed this in, for the check and the success rate.
# The file checking says that the check comes next: until then, no model works on the
# issue. Work of the strong model is checked too: it often finishes what others built.
deliver() {
  local f at rows="" now
  now="$(date +%s)"
  rm -f "$work/delivered" "$work/reviewed" "$work/failed" "$work/no-verdict"
  if [ "$on" != "$1" ]; then
    printf '%s\n' "$now" "$m" "$2" "part $on" > "$work/delivered"
    return
  fi
  # The pull request of an inception issue stands for everything built on its branch.
  for f in "$SOTAI/work/$name"/construction-*/delivered; do
    [ "$(sed -n 4p "$f" 2>/dev/null)" = "part $1" ] || continue
    at="${f%/delivered}"
    rows="$rows${at##*-} $(sed -n 2p "$f") $(sed -n 1p "$f")
"
    rm -f "$f" "$at/reviewed"
  done
  if [ -e "$work/correcting" ]; then
    # The same work as before, so it counts for those who handed it in then.
    rows="$(cat "$work/kept" 2>/dev/null)
"; rm -f "$work/correcting"
  elif [ -s "$work/change" ]; then
    rows="$rows$(cat "$work/kept" 2>/dev/null)"; rows="${rows:+$rows
}"
    rows="$rows$1 $m $now
"
  fi
  touch "$work/checking"
  { printf '%s\n' "$now" "$m" "$2"; printf '%s' "$rows"; } > "$work/delivered"
}

summary() { head -n 1 "$work/report.md" 2>/dev/null | sed 's/^#* *//' | cut -c 1-300; }

# The approval is used up: the issue waits for the developer.
unapprove() {
  mkdir -p "$SOTAI/work/$name"
  approved_at "$1" > "$SOTAI/work/$name/approval-$1" || log "could not read when #$1 was approved"
  remove_approve "$1" || log "could not remove approve from #$1. Remove it, and add it again to go on"
}

# check_errors: what the check found and no model fixed, for a comment
check_errors() {
  [ -s "$work/check.txt" ] || return 0
  printf '\n\nNothing is built before these errors are fixed:\n\n%s' "$(sed 's/^error: /- /' "$work/check.txt")"
}

# report_unconfirmed <number>: tell the developer what the check could not confirm.
# The agent may have chosen it for a good reason, or made it up.
report_unconfirmed() {
  local found
  found="$(grep '^warning: ' "$work/checked.txt" 2>/dev/null | sed 's/^warning: /- /')"
  [ -n "$found" ] || return 0
  comment_issue "$1" "The work goes on, but the check could not confirm this. A name that the project does not mention is the agent's own choice. If you do not agree, remove the label approve, and say so here:

$found" || log "could not comment on #$1"
}

# unfinished <number>: hand the issue back, or keep the approval and try again
unfinished() {
  if [ "$result" = handed ]; then
    log "$slug: #$1 goes to:$(at="${work##*/}"; printf ' %s' $(takers "${at%-*}" "$1"))"; return
  elif [ "$result" = retry ]; then
    notify_daily "$slug #$1 waits: ${reason}It will be retried. $(issue_url "$1")"
    return
  fi
  [ "$result" = exhausted ] && {
    comment_issue "$1" "No configured model could finish this. $(summary)$(check_errors)" \
      || log "could not comment on #$1"
  }
  # The approval of an inception issue covers its parts, so the work on all of them stops.
  unapprove "$on"
  notify "$slug #$1 needs you: $(summary) Label #$on approve again to go on. $(issue_url "$1")"
}

run_inception() {
  run_task inception "$1" "issue #$1"
  [ "$DRY" = 1 ] && return
  if [ "$result" = done ]; then
    report_unconfirmed "$1"
    notify "$slug #$1: the construction issues exist, and the work on them starts. $(summary) $(issue_url "$1")"
  else
    unfinished "$1"
  fi
}

run_construction() {
  local open url
  run_task construction "$1" "issue #$1"
  [ "$DRY" = 1 ] && return
  if [ "$result" = done ] && [ "$on" != "$1" ]; then
    deliver "$1" "$(issue_url "$1")"
    log "$slug: #$1 is built on sotai/$on"; return
  fi
  if [ "$result" = done ]; then
    url="$(ready_pr "$1" | head -n 1)"
    deliver "$1" "$url"
    log "$slug: the pull request of #$1 is open, and the check comes next: $url"
    [ -z "$REVIEW_HOURS" ] || within_hours "$REVIEW_HOURS" \
      || notify "$slug #$1: the pull request is open. The check waits until $REVIEW_HOURS, and may still change it. $url"
  else
    if [ "$result" = exhausted ] && [ ! -s "$work/report.md" ]; then
      open="$(ready_pr "$1" | head -n 1)"
      [ -z "$open" ] || echo "The pull request is open, but the agent did not confirm that it is finished. Check it with care: $open" > "$work/report.md"
    fi
    unfinished "$1"
  fi
}

# rested <phase-id>: with --scheduled, not a task on which this model failed within the
# last hour: a crash or a usage limit would start new sessions without end.
rested() {
  [ "$SCHEDULED" = 0 ] || [ -z "$(find "$SOTAI/work/$name/$1/failed-$m" -mmin -60 2>/dev/null)" ]
}

# Close an inception issue once every construction issue that names it is closed.
finish_inception() {
  local n="$1" states
  states="$(linked_states "$n")" || return
  [ -n "$states" ] || return
  echo "$states" | grep -q open && return
  log "$slug: every construction issue of #$n is closed"
  [ "$DRY" = 1 ] && return
  close_issue "$n" "All construction issues are closed." \
    && notify "$slug #$n is complete. $(issue_url "$n")"
}

# settle: what did the developer do with the pull requests that were handed in?
settle() {
  local f
  for f in "$SOTAI/work/$name"/construction-*/delivered; do
    [ -s "$f" ] && ! grep -q '^part ' "$f" || continue
    case "$(pr_state "$(sed -n '3s,.*/,,p' "$f")" 2>/dev/null)" in
      merged) judged pass "${f%/delivered}" ;;
      closed) judged fail "${f%/delivered}"
        # Closed before the check was over: the issue must not be built again.
        [ ! -e "${f%/delivered}/checking" ] || unapprove "$(basename "${f%/delivered}" | sed 's/.*-//')" ;;
      *) continue ;;
    esac
    rm -f "${f%/delivered}/checking" "${f%/delivered}/rounds"
  done
}

# add_construction <number> <branch number> [built ...]: a task, unless it has to wait
add_construction() {
  local n="$1" on="$2" waits; shift 2
  [ ! -e "$SOTAI/work/$name/construction-$n/checking" ] || return 0   # the check comes first
  rested "construction-$n" && takes "$m" construction "$n" || return 0
  if ! waits="$(waiting_for "$n" "$@")"; then log "$slug: could not read what #$n depends on"
  elif [ -n "$waits" ]; then log "$slug: #$n waits for $waits"
  else tasks="${tasks}construction $n $on
"; fi
}

# only_part <inception issue>: its construction issue, when there is just one, and it is
# not built. A "whole" model builds it and opens the pull request in one session. Once it
# started so, or as a part, everybody goes on the same way.
# Fails when the Git service does not answer.
only_part() {
  local one at="$SOTAI/work/$name/construction"
  one="$(linked_issues "$1")" || return 1
  case "$one" in ''|*[!0-9]*) return 0 ;; esac
  [ -e "$at-$1/only" ] || { [ "$mode" = whole ] && [ ! -e "$at-$one" ]; } || return 0
  is_built "$one"
  case $? in 1) echo "$one" ;; 2) return 1 ;; esac
}

# find_parts <inception issue>: what is next on its branch: the construction issues that
# are not built yet, or else the pull request. A new construction issue does not go into
# a pull request that is open already.
find_parts() {
  local n="$1" i linked open built="" left="" one waits
  linked="$(linked_issues "$n" | sort -n; exit "${PIPESTATUS[0]}")" && open="$(open_pr "$n")" \
    || { log "$slug: could not read the construction issues of #$n"; return; }
  if [ -z "$open" ]; then
    for i in $linked; do
      is_built "$i"
      case $? in
        0) built="$built $i" ;;
        1) left="$left $i" ;;
        *) log "$slug: could not read #$i"; return ;;
      esac
    done
    one="$(only_part "$n")" || { log "$slug: could not read the construction issues of #$n"; return; }
    if [ -n "$one" ]; then
      if ! waits="$(waiting_for "$one")"; then log "$slug: could not read what #$one depends on"
      elif [ -n "$waits" ]; then log "$slug: #$one waits for $waits"
      else add_construction "$n" "$n"; fi
      return
    fi
    for i in $left; do add_construction "$i" "$n" $built; done
    [ -z "$left" ] && [ -n "$built" ] || return 0
  fi
  add_construction "$n" "$n"
}

# find_tasks: set tasks to what the model $m may do in this project now, one
# "<phase> <id> <branch number>" on each line. Uses inceptions and constructions.
find_tasks() {
  local n rc parent today
  tasks=""
  for n in $inceptions; do
    inception_done "$n"; rc=$?
    if [ "$rc" = 1 ] || { [ "$rc" = 0 ] && [ -e "$SOTAI/work/$name/inception-$n/unchecked" ]; }; then
      rested "inception-$n" && takes "$m" inception "$n" && tasks="${tasks}inception $n $n
"
    elif [ "$rc" = 0 ]; then find_parts "$n"; fi
  done
  for n in $constructions; do
    parent="$(parent_of "$n")" || { log "$slug: could not read #$n"; continue; }
    # The approval of its inception issue covers it already.
    [ -n "$parent" ] && printf '%s\n' "$inceptions" | grep -qx "$parent" && continue
    add_construction "$n" "$n"
  done
  # Operation reports once a day, however often sotaispace runs.
  today="$(date +%F)"
  if grep -q '^## Production' "$dir/AGENTS.md" 2>/dev/null && rested "operation-$today" \
    && [ ! -e "$SOTAI/work/$name/operation-$today/reported" ] && takes "$m" operation "$today"; then
    tasks="${tasks}operation $today -
"
  fi
}

run_operation() {
  run_task operation "$1" "report on production"
  [ "$DRY" = 1 ] && return
  case "$result" in retry|handed) ;; *) touch "$work/reported" ;; esac
  case "$result" in
    done) notify "$slug operation: $(summary) Full report: $work/report.md" ;;
    retry) notify_daily "$slug operation: no report. $reason" ;;
    handed) ;;
    *) notify "$slug operation: no report. $(summary) See $work/agent.log" ;;
  esac
}

# run_project: one task for the model $m, so that others get their turn in between.
# Fails when it did nothing.
run_project() {
  local inceptions constructions tasks n phase id on stack parts only busy="$LOCK/projects/$name" wanted="$LOCK/wanted/$name" mine=1
  if [ "$DRY" = 0 ]; then
    # Another model waits for this project, and it is that one's turn.
    if [ -n "$(find "$wanted" -mmin -10 2>/dev/null)" ] && [ "$(cat "$wanted" 2>/dev/null)" != "$m" ]; then return 1; fi
    # Without a task, the other model only looks what there is to do: wait for it.
    until mkdir "$busy" 2>/dev/null; do
      [ ! -s "$busy/task" ] || { mine=0; break; }
      kill -0 $$ 2>/dev/null || return 1
      sleep 1
    done
  fi
  if ! inceptions="$(approved inception)" || ! constructions="$(approved construction)"; then
    [ "$mine" = 0 ] || rm -rf "$busy"
    notify_daily "$slug: could not read the issues."; return 1
  fi
  find_tasks
  if [ "$mine" = 0 ]; then
    # Ask for the next turn, unless all there is to do is being done right now.
    tasks="$(printf '%s' "$tasks" | grep -vxF -- "$(cat "$busy/task" 2>/dev/null)")"
    [ -z "$tasks" ] || echo "$m" > "$wanted"
    return 1
  fi
  [ "$(cat "$wanted" 2>/dev/null)" = "$m" ] && rm -f "$wanted"
  for n in $inceptions; do finish_inception "$n"; done
  [ "$DRY" = 1 ] || settle

  result=retry
  while read -r phase id on <&4; do
    [ -n "$phase" ] || continue
    [ "$DRY" = 1 ] || echo "$phase $id $on" > "$busy/task"
    stack=0; parts=""; only=""
    if [ "$phase" = construction ] && printf '%s\n' "$inceptions" | grep -qx "$id"; then
      stack=1; parts="$(linked_issues "$id" | sort -n)"
      only="$(only_part "$id")" || { log "$slug: could not read the construction issues of #$id"; continue; }
    fi
    if [ "$phase" != operation ] && ! prepare; then
      notify_daily "$slug: skipped #$id, the clone has local changes, is not on the default branch, or cannot be updated."
      continue
    fi
    "run_$phase" "$id"
    # What has to wait does not hold up the rest.
    [ "$result" = retry ] || break
  done 4<<< "$tasks"
  if [ "$result" = handed ]; then
    # Wake the one that takes over.
    read -r n _ <<< "$(takers "$phase" "$id")"
    echo "$n" > "$wanted"
  fi
  rm -rf "$busy"
  [ "$result" != retry ] || return 1
  news
}

# check_time: may the check run now? Only the strong model has hours.
check_time() { [ -z "$STRONG_MODEL" ] || [ -z "$REVIEW_HOURS" ] || within_hours "$REVIEW_HOURS"; }

# check_project: check the pull requests that were handed in against the request, while
# other models work on. The strong model does it. Without one, the model that handed it
# in does, in a new session. The checker changes nothing itself.
check_project() {
  local f of id approved
  [ "$DRY" = 1 ] || settle
  for f in "$SOTAI/work/$name"/construction-*/delivered; do
    of="${f%/delivered}"; id="${of##*-}"
    [ -s "$f" ] && ! grep -q '^part ' "$f" || continue
    if [ -z "$STRONG_MODEL" ]; then
      # One that was handed in before STRONG_MODEL was emptied waits for nobody.
      [ -e "$of/checking" ] || continue
      case " $(workers construction) " in *" $(sed -n 2p "$f") "*) [ "$(sed -n 2p "$f")" = "$m" ] || continue ;; esac
    fi
    if [ -e "$of/checking" ]; then
      # Without the approval, the developer stopped the work.
      approved="$(approved inception; approved construction)"
      printf '%s\n' "$approved" | grep -qx "$id" || continue
    fi
    if [ ! -e "$of/reviewed" ]; then
      rested "final-check-construction-$id" && check_time || continue
      run_check "$of"
    fi
    if [ "$DRY" = 0 ] && [ -e "$of/checking" ] && [ -e "$of/reviewed" ]; then after_check "$of"; fi
  done
}

# rounds <work folder>: how often findings of the check went back to be corrected
rounds() { cat "$1/rounds" 2>/dev/null || echo 0; }

# after_check <work folder of the work>: correct it, or give it to the developer
after_check() {
  local work="$1" id="${1##*-}" url verdict round words
  url="$(sed -n 3p "$work/delivered")"
  # Merged or closed in the meantime: settle deals with that.
  [ "$(pr_state "${url##*/}" 2>/dev/null)" = open ] || return
  verdict="$(cat "$work/reviewed")"; round="$(rounds "$work")"
  if [ "$verdict" = fail ] && [ "$round" -lt "${CHECK_ROUNDS:-3}" ]; then
    results_in "$work/delivered" "$id" > "$work/kept"
    # A later approval of the developer differs from this first line, and counts as new.
    words="$(change_request "$id")" && new_change "$id" "$url" "${words:-check}" \
      || { log "$slug: could not start the correction of #$id"; return; }
    touch "$work/correcting"; echo $((round + 1)) > "$work/rounds"
    rm -f "$work/delivered" "$work/reviewed" "$work/checking" "$work/status"
    log "$slug: #$id goes back to be corrected, round $((round + 1)) of ${CHECK_ROUNDS:-3}"
    news; return
  fi
  case "$verdict" in
    pass) words="The check passed." ;;
    fail) words="The check has findings that are still open. Look at them first." ;;
    *) words="The check gave no result. Look at it with care." ;;
  esac
  [ -n "$STRONG_MODEL" ] || words="$words No strong model checked it, only $(sed -n 2p "$work/delivered") itself."
  unapprove "$id"; rm -f "$work/checking" "$work/rounds"
  notify "$slug #$id: the pull request is ready to review. $words $(work="$SOTAI/work/$name/final-check-construction-$id" summary) $url"
}

# check_list [commit]: what to check, or after a correction, what changed since the commit.
# Left to itself, a small model checks everything first and writes nothing down, and its
# work is lost at the time limit. Few lines: with one for each rule of the request, a trial
# took more than an hour, with these four half an hour.
check_list() {
  if [ -n "${1:-}" ]; then
    echo "- [ ] Is each earlier finding solved? Try each one again, as the comment on the pull request says"
    echo "- [ ] Did the correction break something? Read git diff $1...HEAD, and use what it touches"
  else
    echo "- [ ] Which rules do the request and its comments set? Try them all with one or two scripts. Which ones does the result break?"
    echo "- [ ] Use it as a normal user would, with real data, and with empty, missing, and wrong input. What is wrong, or not as the request says?"
    echo "- [ ] Read the whole diff with its documents: does something fail, lose data, open a security hole, or say what is not true? Is something missing?"
  fi
  echo "- [ ] Run the build and the tests as AGENTS.md describes"
}

# run_check <work folder of the work>
run_check() {
  local clone="$dir" of="$1" at="${1##*/}" when who url ref what verdict word last=1 since
  local dir work id on mode=whole stack=0 parts="" only="" rows bad issue by at_time one start size rc end commit noted
  id="${at##*-}"; on="$id"
  { read -r when; read -r who; read -r url; } < "$of/delivered"
  log "$slug: check the pull request of #$id by $who"
  [ "$DRY" = 1 ] && return
  work="$SOTAI/work/$name/final-check-$at"; dir="$work/tree"; ref="origin/sotai/$id"
  what="pull request ${url##*/}, made for issue #$id"
  rows="$(results_in "$of/delivered" "$id")"
  [ "$rows" = "$id $who $when" ] \
    || what="$what. It contains these construction issues: $(printf '%s\n' "$rows" | awk '{ printf "%s#%s", s, $1; s = ", " }')"
  mkdir -p "$work"; rm -f "$work/status" "$work/failed" "$work/report.md" "$work/failed-$m"
  git -C "$clone" fetch -q
  git -C "$clone" worktree remove --force "$dir" 2>/dev/null; rm -rf "$dir"; git -C "$clone" worktree prune
  if ! git -C "$clone" worktree add -q --detach "$dir" "$ref"; then
    log "$slug: could not check out $ref"; touch "$work/failed-$m"; return
  fi
  # The notes of a check that was cut off are good for the same commit only.
  commit="$(git -C "$dir" rev-parse HEAD) $when"
  if [ "$(cat "$work/commit" 2>/dev/null)" != "$commit" ]; then
    rm -f "$work/review.md" "$work/since"
    [ "$(rounds "$of")" = 0 ] || cut -d ' ' -f 1 "$work/commit" > "$work/since" 2>/dev/null
    echo "$commit" > "$work/commit"
  fi
  since="$(cat "$work/since" 2>/dev/null)"
  [ -s "$work/review.md" ] || check_list "$since" > "$work/review.md"
  [ -z "$since" ] || what="$what. It was corrected after an earlier check, whose findings are in the comments on it. Check the correction: git diff $since...HEAD"
  echo "=== $(date '+%F %T') $m" >> "$work/agent.log"
  size="$(($(wc -c < "$work/agent.log")))"; start="$(date +%s)"
  noted="$(cat "$work/review.md" 2>/dev/null)"
  run_session final-check "check $what"; rc=$?
  git -C "$clone" worktree remove --force "$dir"
  verdict="$(cat "$work/status" 2>/dev/null | tr -d '[:space:]')"
  case "$verdict" in pass) word=passed ;; fail) word="found problems" ;; *) verdict="" ;; esac
  [ -s "$work/report.md" ] || verdict=""
  end="${verdict:-error}"; [ "$rc" != 142 ] || end="${verdict:-timeout}"
  keep_session "$start" final-check "$id" 1 "$end" "$([ -n "$verdict" ] && echo moved || echo still)" "$work/agent.log" "$size"
  if [ -z "$verdict" ]; then
    # Cut off, but it noted more than the one before: the next one goes on from there.
    if [ "$rc" = 142 ] && [ "$(cat "$work/review.md" 2>/dev/null)" != "$noted" ]; then
      log "$slug: the check of #$id goes on in another session"
    else no_verdict; fi
    return
  fi
  # The developer may have decided, or asked for a change, in the meantime.
  [ "$(head -n 1 "$of/delivered" 2>/dev/null)" = "$when" ] || return
  { printf '**Check by %s: %s**\n\n' "$m" "$word"
    [ "$m" != "$who" ] || printf 'The model that handed it in checked it, in a new session. It may miss its own mistakes.\n\n'
    cat "$work/report.md"; printf '\n\n%s\n' "$REVIEW"; } > "$work/comment.md"
  comment_pr "${url##*/}" "$work/comment.md" \
    || { log "could not comment on $url"; touch "$work/failed-$m"; return; }
  echo "$verdict" > "$of/reviewed"
  # What goes back to be corrected is not a result yet.
  if [ -e "$of/checking" ] && [ "$verdict" = fail ] && [ "$(rounds "$of")" -lt "${CHECK_ROUNDS:-3}" ]; then last=0; fi
  [ -e "$of/checking" ] || notify "$slug #$id: the check $word. $(summary) $url"
  [ "$last" = 1 ] || return 0
  # Which of the issues in a pull request failed? When the check does not say, the
  # problem lies between them, and only the developer's verdict counts.
  bad=""
  if [ "$verdict" = fail ]; then
    bad="$(grep -oE '[0-9]+' "$work/failed" 2>/dev/null | grep -xF -- "$(printf '%s\n' "$rows" | cut -d ' ' -f 1)")"
    if [ -n "$bad" ]; then printf '%s\n' "$bad" > "$of/failed"
    elif [ "$(printf '%s\n' "$rows" | wc -l)" -gt 1 ]; then rows=""; fi
  fi
  while read -r issue by at_time; do
    [ -n "$issue" ] || continue
    one="$verdict"
    [ -z "$bad" ] || printf '%s\n' "$bad" | grep -qx "$issue" || one=pass
    record "$at_time" "$by" construction "$issue" "$one" review "$id"
  done <<< "$rows"
}

# no_verdict: the check ended without a result, such as at a usage limit. It is tried
# again after a while. The strong model may be away for days, and the work waits for it.
# A local one that fails three times would fail again, so the developer gets the work.
no_verdict() {
  local tries
  touch "$work/failed-$m"
  log "$slug: the check of #$id gave no result; see $work/agent.log"
  [ -e "$of/checking" ] || return 0
  if [ -n "$STRONG_MODEL" ]; then
    notify_daily "$slug #$id: the pull request waits for its check by $m, which gave no result. It will be retried. $url"; return
  fi
  tries=$(($(cat "$of/no-verdict" 2>/dev/null || echo 0) + 1)); echo "$tries" > "$of/no-verdict"
  [ "$tries" -lt 3 ] || echo none > "$of/reviewed"
}

# sotaispace's own repository is not a project, even when another clone of it is here.
self="$(find_remote "$WORKSPACE" && echo "$host/$slug" | tr '[:upper:]' '[:lower:]')"

# find_projects: every project in the workspace, as "folder<TAB>host<TAB>owner/repo<TAB>service"
find_projects() {
  local d
  projects=""
  for d in "$WORKSPACE"/*/; do
    if [ ! -e "$d/.git" ]; then
      # Only the developer knows when the README is finished, so ask, and create nothing.
      if [ -s "$d/README.md" ]; then
        tell_once "$(basename "$d")" "Is the README.md finished? Then run .sotai/bin/add.sh $(basename "$d") in $WORKSPACE. It asks where to put the repository."
      else log "skipped $(basename "$d"): not a clone of a repository, and no README.md yet"; fi
      continue
    fi
    if find_remote "$d" || { recognize "$(git -C "$d" remote get-url origin 2>/dev/null)" && find_remote "$d"; }; then
      [ "$(echo "$host/$slug" | tr '[:upper:]' '[:lower:]')" = "$self" ] \
        && { log "skipped $(basename "$d"): a clone of sotaispace itself"; continue; }
      # Not while a session works there.
      [ -d "$LOCK/projects/$(basename "$d")" ] || git -C "$d" fetch -q || log "could not fetch $d"
      projects="$projects$(basename "$d")	$host	$slug	$service
"
    else
      tell_once "$(basename "$d")" "Its origin is not on a known Git service. Name the server with git_service in .sotai/config.env."
    fi
  done
}

# joined: was this project, as its clone names it, prepared before?
joined() { [ "$(cat "$SOTAI/work/$name/joined" 2>/dev/null)" = "$origin" ]; }

# join_project: prepare a project that is new in the workspace, so that putting its clone
# there is all the developer does
join_project() {
  [ "$DRY" = 0 ] && ! joined || return 0
  mkdir "$LOCK/joining-$name" 2>/dev/null || return 0   # another lane does it
  if create_labels >/dev/null 2>&1 && { ! declare -F service_join >/dev/null || service_join "$dir"; }; then
    mkdir -p "$SOTAI/work/$name" && echo "$origin" > "$SOTAI/work/$name/joined"
    log "$slug is in the workspace now"
  else
    tell_once "$name" "Cannot create the labels in $host/$slug. Does your login there have the right to?"
  fi
  rmdir "$LOCK/joining-$name"
}

# cannot_read: say why, when the developer can change it. Otherwise it may be the network.
cannot_read() {
  local why
  if why="$( { use_service && service_login; } 2>&1)"; then log "skipped $name: cannot read $host/$slug"
  else tell_once "$name" "$(printf '%s' "$why" | tr '\n' ' ')"; fi
}

# each_project <function> [project ...]: call it for each project. Succeeds when one
# of the calls did.
each_project() {
  local call="$1" match wanted did=1; shift
  while IFS='	' read -r name host slug service <&3; do
    if [ $# -gt 0 ]; then
      match=0
      for wanted in "$@"; do [ "${wanted%/}" = "$name" ] && match=1; done
      [ "$match" = 1 ] || continue
    fi
    dir="$WORKSPACE/$name"
    others="$(printf '%s' "$projects" | awk -F '\t' -v me="$name" -v ws="$WORKSPACE" '$1 != me { print "- " $1 " (" $2 "/" $3 "), in " ws "/" $1 }')"
    unset -f service_join   # of the project before, on another service
    origin="$host/$slug"   # service_open may write it in another way
    if use_service 2>/dev/null && { joined || service_login 2>/dev/null; } && service_open; then join_project; "$call" && did=0
    else cannot_read; fi
  done 3< <(printf '%s' "$projects")
  return "$did"
}

# turns <model ...>: the projects these models wait for
turns() {
  local f m
  for f in "$LOCK/wanted"/*; do
    [ -f "$f" ] || continue
    for m in "$@"; do [ "$(cat "$f" 2>/dev/null)" != "$m" ] || basename "$f"; done
  done
}
forget_turns() { local w; turns "$1" | while IFS= read -r w; do rm -f "$LOCK/wanted/$w"; done; }

# news: something changed that may give another model work, such as a finished part.
# Lanes that found nothing before that look again.
news() { echo "$RANDOM$RANDOM$RANDOM" > "$LOCK/news"; }

# run_lane <models> [project ...]: work until the run ends. When there is nothing to
# do, look again at news and every five minutes, as long as another lane works. The file
# in idle/ holds the news the lane knew when it looked.
run_lane() {
  local models="$1" m w did i seen first=1 mode health cmd; shift
  local idle="$LOCK/idle/${models%% *}"
  while kill -0 $$ 2>/dev/null; do   # not without the run that started it
    did=0; seen="$(cat "$LOCK/news")"
    for m in $models; do forget_turns "$m"; done
    [ "$first" = 1 ] || find_projects   # new projects, and what was pushed since
    first=0
    for m in $models; do
      lane="$m"; use_model "$m"
      if ! alive; then
        notify_daily "$m does not respond. The work waits for it, or goes on with other models."; continue
      fi
      # Nothing else uses its server now: the models there are all in this lane.
      [ "$DRY" = 1 ] || [ "${SESSION_TIMEOUT:-auto}" != auto ] || measure
      if [ "$m" = "${STRONG_MODEL:-$m}" ] && check_time; then each_project check_project "$@"; fi
      each_project run_project "$@" && did=1
    done
    [ "$DRY" = 0 ] || return 0
    SCHEDULED=1   # what failed just now rests, also in a run started by hand
    [ "$did" = 0 ] || continue
    # A lane that waits for its turn is not idle: the run must not end before it had it.
    [ -n "$(turns $models)" ] || echo "$seen" > "$idle"
    i=0
    while [ "$i" -lt 60 ]; do
      [ ! -e "$LOCK/stop" ] || return 0
      [ "$(cat "$LOCK/news")" = "$seen" ] || break
      sleep 5; i=$((i + 1))
      for w in $(turns $models); do [ -d "$LOCK/projects/$w" ] || break 2; done
    done
    rm -f "$idle"
    [ ! -e "$LOCK/stop" ] || return 0
  done
}

# run_helper <model>: write drafts for the inception issues that other models work on,
# until the run ends. It takes no other work, and the run does not wait for it.
run_helper() {
  local m="$1" f at n id name dir mode health cmd did
  lane="$m"; use_model "$m"
  # What a run that was stopped left behind
  for f in "$SOTAI/work"/*/inception-*/parts/*.owner; do
    [ "$(cut -d ' ' -f 1 "$f" 2>/dev/null)" != "$m" ] || rm -f "$f"
  done
  while kill -0 $$ 2>/dev/null; do
    did=0
    for f in "$LOCK/projects"/*/task; do
      [ -s "$f" ] || continue
      name="$(basename "$(dirname "$f")")"; dir="$WORKSPACE/$name"
      read -r n id at < "$f" || continue
      at="$SOTAI/work/$name/inception-$id"
      [ "$n" = inception ] && [ -n "$(open_parts "$at/parts")" ] && alive || continue
      [ "${SESSION_TIMEOUT:-auto}" != auto ] || measure
      help_with "$at" "$id" && did=1
    done
    [ "$did" = 0 ] || continue
    # In the background, so that a signal to stop reaches the helper at once.
    sleep 5 & session=$!
    wait "$session"; session=""
  done
}

# help_with <work folder> <inception issue>: one draft. Fails when there is no part that
# is worth beginning.
help_with() {
  local parts="$1/parts" n main mine theirs s
  main="$(cat "$1/main" 2>/dev/null)"
  s="$(speed)" || return 1
  mine="$(part_time "$parts" "$m" $s "$HELPER_READS" "$HELPER_WRITES")" || return 1
  s="$(m="$main"; use_model "$m" 2>/dev/null; speed)" || s="0 0"
  theirs="$(part_time "$parts" main $s "$MAIN_READS" "$MAIN_WRITES")" || return 1
  n="$(choose_part "$parts" "$m" "$mine" "$theirs")" && take_part "$parts" "$n" "$m" || return 1
  log "$name: writes a draft of part $n of #$2, in about $((mine / 60)) minutes"
  if write_draft "$parts" "$n" "$2" "$((mine * 2))" "$m"; then
    keep_time "$parts" "$n" "$m"
    log "$name: the draft of part $n of #$2 is ready"
  elif [ "$(owner "$parts" "$n")" = "$m" ]; then
    touch "$parts/$n.not-$m"; rm -f "${parts:?}/$n.owner"
    log "$name: no draft of part $n of #$2: $(tail -n 1 "$parts/$n.log" 2>/dev/null)"
  else log "$name: part $n of #$2 was needed before the draft was ready"; fi
}

# own_parts <inception issue>: before a session of a model that works step by step, turn
# its parts into issues, one after the other. The model writes, or corrects the draft of a
# helper, in the same way as a helper: without tools. With tools, a small model reads the
# same rules and facts again and again. What fails here is left to the session.
own_parts() {
  local parts="$work/parts" n s time rc=0 title
  s="$(speed)" && time="$(part_time /dev/null - $s "$HELPER_READS" "$HELPER_WRITES")" || return 0
  ! has_helper || echo "$m" > "$work/main"
  while n="$(main_part "$parts")" && [ ! -e "$parts/$n.not-main" ]; do
    if [ -e "$parts/$n.draft" ]; then log "$slug: corrects the draft of part $n of #$1"
    else
      [ "$(owner "$parts" "$n")" = main ] || echo "main $(date +%s)" > "$parts/$n.owner"
      log "$slug: writes part $n of #$1, in about $((time / 60)) minutes"
    fi
    echo "$slug: inception $1" > "$LOCK/doing/$lane"
    write_draft "$parts" "$n" "$1" "$((time * 2))" main; rc=$?
    rm -f "$LOCK/doing/$lane"
    if [ "$rc" != 0 ]; then
      log "$slug: part $n of #$1 is left to a session: $(tail -n 1 "$parts/$n.log" 2>/dev/null)"
      # A server that is gone says nothing about the part.
      ! alive || touch "$parts/$n.not-main"
      return
    fi
    title="$(head -n 1 "$parts/$n.md" | sed 's/^#* *//')"
    (cd "$dir" && SOTAI_DIR="$dir" SOTAI_WORK="$work" SOTAI_ISSUE="$1" \
      bash "$SOTAI/bin/hub.sh" create-issue "$title" "$parts/$n.final") > "$parts/$n.log" 2>&1 </dev/null \
      || { log "$slug: could not create the issue of part $n of #$1: $(tail -n 1 "$parts/$n.log")"; return; }
    log "$slug: part $n of #$1 is issue #$(cat "$parts/$n.issue" 2>/dev/null)"
  done
}

# write_draft <parts> <n> <inception issue> <seconds> <owner>: ask the model $m for the
# text, and let it correct what the check finds, twice. A helper writes <n>.draft. The main
# model writes <n>.final, from the draft if there is one. Fails when that is not enough,
# when the time is over, or when the part has another owner now.
write_draft() {
  local at="$1/$2" parts="$1" n="$2" until=$(($(date +%s) + $4)) who="$5" try said id rc to=draft think="$HELPER_THINKS"
  [ "$who" != main ] || to=final
  id="$(served "$(address)")" || { echo "the server did not say which model it has" > "$at.log"; return 1; }
  : > "$at.log"
  { sed "s/#NUMBER/#$3/g" "$SOTAI/templates/draft.md"
    printf '\n# The request, issue #%s\n\n' "$3"; cat "$parts/request.md"
    printf '\n# What was decided\n\n'; cat "$parts/../choices.md" 2>/dev/null
    printf '\n# All issues of this request\n\n'; list_parts "$parts"
    printf '\n# Your part\n\n'; cat "$at.md"
    if [ "$to" = final ] && [ -s "$at.draft" ]; then
      printf '\n# A draft\n\nAnother model wrote this. Compare it with your part, correct it, and reply with the whole text.\nRemove what nobody asked for, and settle what contradicts itself or another issue.\n\n'; cat "$at.draft"
    fi; } > "$at.said-1"
  said=("$at.said-1")
  for try in 1 2 3; do
    rc=$((until - $(date +%s))); [ "$rc" -gt 0 ] || { echo "the time was over" >> "$at.log"; return 1; }
    perl "$SOTAI/bin/text.pl" ask "$id" "$HELPER_WRITES" "$think" "${said[@]}" > "$at.ask" 2>> "$at.log" || return 1
    curl -sf --max-time "$rc" -H 'Content-Type: application/json' \
      --data-binary "@$at.ask" -o "$at.reply" "$(address)/v1/chat/completions" </dev/null &
    session=$!
    while kill -0 "$session" 2>/dev/null; do
      [ "$to" = final ] || [ "$(owner "$parts" "$n")" = "$who" ] || kill "$session" 2>/dev/null
      sleep 1
    done
    { wait "$session"; rc=$?; } 2>/dev/null
    session=""
    [ "$rc" = 0 ] || { echo "the server gave no answer in time (curl $rc)" >> "$at.log"; return 1; }
    perl "$SOTAI/bin/text.pl" answer < "$at.reply" 2>> "$at.log" > "$at.said-$((try * 2))" || return 1
    # Some models put a sentence in front of the text.
    perl -0777 -pe 's/\A.*?(?=^Inception: #)//ms' "$at.said-$((try * 2))" > "$at.text"
    if (cd "$dir" && SOTAI_DIR="$dir" bash "$SOTAI/bin/check.sh" draft "$at.text") > "$at.check" 2>&1; then
      [ "$to" = final ] || [ "$(owner "$parts" "$n")" = "$who" ] || return 1
      mv "$at.text" "$at.$to"; return
    fi
    { echo "The check of your text says:"; echo; cat "$at.check"; echo
      echo "Correct every error, and reply with the whole text again."; } > "$at.said-$((try * 2 + 1))"
    said=("${said[@]}" "$at.said-$((try * 2))" "$at.said-$((try * 2 + 1))"); think="$CORRECTION_THINKS"
  done
  echo "the check found errors three times" >> "$at.log"; return 1
}

find_projects
for wanted in "$@"; do
  printf '%s' "$projects" | cut -f 1 | grep -qxF -- "${wanted%/}" || log "no such project: $wanted"
done

if [ "$DRY" = 1 ]; then
  while read -r models <&5; do run_lane "$models" "$@"; done 5<<< "$(lanes)"
  exit
fi

pids=""; helping=""; count=0
# stop <exit code>: end the sessions, and say what they were working on. The next run
# goes on with the same step. A lane may be in a command that takes minutes, such as a
# question to a model, and ends after it. Do not wait for that: launchd and systemd
# would lose patience, and call it a failure.
stop() {
  local doing i=0
  trap '' INT TERM
  doing="$(cat "$LOCK/doing"/* 2>/dev/null | awk '{ printf "%s%s", s, $0; s = ", " }')"
  log "stopped${doing:+ while working on $doing}"
  kill $pids $helping 2>/dev/null
  while [ "$i" -lt 10 ] && kill -0 $pids 2>/dev/null; do sleep 1; i=$((i + 1)); done
  exit "$1"
}
trap 'stop 130' INT
trap 'stop 0' TERM   # the way launchd and systemd stop a run, so it is no failure
while read -r models <&5; do
  (
    trap '{ echo gone > "$LOCK/idle/${models%% *}"; } 2>/dev/null' EXIT
    trap '[ -z "$session" ] || { kill "$session"; wait "$session"; } 2>/dev/null; exit 143' TERM
    run_lane "$models" "$@"
  ) &
  pids="$pids $!"; count=$((count + 1))
done 5<<< "$(lanes)"
for m in ${HELPERS:-}; do
  (
    trap '[ -z "$session" ] || kill "$session" 2>/dev/null; exit 143' TERM
    run_helper "$m"
  ) &
  helping="$helping $!"
done
# all_idle: did every lane find nothing to do, and know the latest news?
all_idle() { [ "$(cat "$LOCK/idle"/* 2>/dev/null | grep -cxF -e gone -e "$(cat "$LOCK/news")")" -ge "$count" ]; }
# The run ends when all lanes are idle at the same time, and none is about to take over.
while :; do
  sleep 1
  [ -z "$(ls "$LOCK/wanted")" ] && all_idle || continue
  touch "$LOCK/stop"
  all_idle && break
  rm -f "$LOCK/stop"
done
[ -z "$helping" ] || kill $helping 2>/dev/null
wait 2>/dev/null
log "finished"
