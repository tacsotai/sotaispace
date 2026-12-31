# The parts of one request, shared with helpers. Sourced by run.sh and hub.sh.
# Works with bash 3.2.
#
# The model that works on an inception issue writes one file for each construction issue
# into parts/ in the work folder, and shares them. It then takes them from the first to
# the last, because later issues need the numbers of earlier ones. A helper writes drafts
# from the last one backwards. In parts/ are:
#   count        how many there are. Written last: from then on they are shared
#   request.md   the text of the inception issue
#   <n>.md       what the issue has to say
#   <n>.owner    who writes it, and since when (seconds). "main" is the model that works
#                on the inception issue. It never waits: what is not ready, it takes
#   <n>.draft    the draft, which passed the check
#   <n>.final    the text of the issue, when the program lets the main model write it
#   <n>.issue    the number of the issue that was created from it
#   <n>.not-<m>  <m> could not write it
#   times.tsv    who wrote a part, and how many seconds it took. For main, until it was an issue

# What a part takes, in tokens. A helper answers once and corrects once. The other model
# starts sessions, reads rules, and creates the issue. Both as in the trials.
HELPER_READS=7000; HELPER_WRITES=16000
# Without a limit, a small model may think until nothing is left to write with.
# To correct what the check found takes less.
HELPER_THINKS=6000; CORRECTION_THINKS=1500
MAIN_READS=90000; MAIN_WRITES=30000

# open_parts <parts>: those that nobody has begun, first to last
open_parts() {
  local n=1 count; count="$(cat "$1/count" 2>/dev/null)" || return 0
  while [ "$n" -le "$count" ]; do
    [ -e "$1/$n.owner" ] || [ -e "$1/$n.draft" ] || [ -e "$1/$n.issue" ] || echo "$n"
    n=$((n + 1))
  done
}

# owner <parts> <n>: who writes it now
owner() { cut -d ' ' -f 1 "$1/$2.owner" 2>/dev/null; }

# main_part <parts>: the part of the main model that is not an issue yet, or else the
# first that is none. Fails when every part is an issue.
main_part() {
  local n=1 first="" count; count="$(cat "$1/count" 2>/dev/null)" || return 1
  while [ "$n" -le "$count" ]; do
    if [ ! -e "$1/$n.issue" ]; then
      [ "$(owner "$1" "$n")" != main ] || { echo "$n"; return; }
      first="${first:-$n}"
    fi
    n=$((n + 1))
  done
  [ -n "$first" ] && echo "$first"
}

# part_time <parts> <who> <reads per second> <writes per second> <reads> <writes>: the
# seconds a part takes. What was measured on this request counts more than the speed.
# Fails when nothing is known.
part_time() {
  { cat "$1/times.tsv" 2>/dev/null; :; } | awk -F '\t' -v who="$2" -v r="$3" -v w="$4" -v reads="$5" -v writes="$6" '
    $1 == who { n++; s += $2 }
    END {
      if (n) print int(s / n)
      else if (r > 0 && w > 0) print int(reads / r + writes / w)
      else exit 1 }'
}

# choose_part <parts> <helper> <its seconds> <seconds of the main model>: the last part
# nobody has begun, when it is ready before the main model has done those in front of it.
# Fails when there is none: the main model is faster alone then.
choose_part() {
  local n before=0 last=0 in_front=0
  for n in $(open_parts "$1"); do
    [ -e "$1/$n.not-$2" ] || { last="$n"; in_front="$before"; }
    before=$((before + 1))
  done
  [ "$last" != 0 ] && [ "$3" -lt $(($4 * in_front)) ] && echo "$last"
}

# list_parts <parts>: every part with its title, and its number when it is an issue
list_parts() {
  local n=1 count number; count="$(cat "$1/count" 2>/dev/null)" || return 0
  while [ "$n" -le "$count" ]; do
    number="$(cat "$1/$n.issue" 2>/dev/null)"
    if [ -n "$number" ]; then number="issue #$number"; else number="no number yet"; fi
    echo "- Part $n, $number: $(head -n 1 "$1/$n.md" | sed 's/^#* *//')"
    n=$((n + 1))
  done
}

# take_part <parts> <n> <who>: fails when somebody else was faster
take_part() { (set -C; echo "$3 $(date +%s)" > "$1/$2.owner") 2>/dev/null; }

# keep_time <parts> <n> <who>
keep_time() {
  local since; since="$(cut -d ' ' -f 2 "$1/$2.owner" 2>/dev/null)"
  [ -z "$since" ] || printf '%s\t%s\n' "$3" "$(($(date +%s) - since))" >> "$1/times.tsv"
}

# part_created <parts> <issue number>: the main model created an issue
part_created() {
  local n; n="$(main_part "$1")" || return 0
  [ "$(owner "$1" "$n")" != main ] || keep_time "$1" "$n" main
  echo "$2" > "$1/$n.issue"
}
