# How well each model does: what it finished or got stuck on, and what the review said.
# Sourced by run.sh. Works with bash 3.2.
#
# results.tsv has one line for each verdict: when the work was handed in (seconds),
# model, project, phase, issue, pass or fail, and who says so (review, developer, or
# run, for a model that got stuck). A later verdict on the same work replaces an
# earlier one, so the developer has the last word. For a construction issue that went
# into the pull request of its inception issue, an eighth column names that one.
RESULTS="$SOTAI/results.tsv"

# record <time> <model> <phase> <issue> <pass|fail> <by> [inception issue]: for the
# project in $name. The strong model is not rated: nobody could take over from it.
record() {
  [ "$2" != "${STRONG_MODEL:-}" ] || return 0
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$name" "$3" "$4" "$5" "$6" "${7:-}" >> "$RESULTS"
}

# verdicts: the last verdict on each piece of work, oldest work first
verdicts() {
  [ -f "$RESULTS" ] || return 0
  awk -F '\t' '{ last[$1 FS $2 FS $3 FS $4 FS $5] = $0 } END { for (k in last) print last[k] }' "$RESULTS" | sort -n
}

# failures <project> <phase> <issue>: how often work on this issue failed. A pull
# request fails once, however many of its construction issues have problems.
failures() {
  verdicts | awk -F '\t' -v p="$1" -v h="$2" -v i="$3" '$3 == p && $4 == h && $6 == "fail" && ($5 == i || ($8 == i && !seen[$8]++)) { n++ } END { print n + 0 }'
}

# rate <model> <project> <phase>: "<passed> <all>" of its latest results. Old ones do
# not count, so a model that lost a kind of work gets another chance later.
rate() {
  verdicts | awk -F '\t' -v m="$1" -v p="$2" -v h="$3" -v since="$(($(date +%s) - ${RATE_DAYS:-14} * 86400))" \
      '$2 == m && $3 == p && $4 == h && $1 >= since { print $6 }' \
    | tail -n "${RATE_RESULTS:-10}" | awk '$1 == "pass" { ok++ } END { print ok + 0, NR }'
}

# good_enough <model> <project> <phase>: is its success rate high enough? With few
# results, nobody knows yet, so it may go on.
good_enough() {
  local ok all
  read -r ok all <<< "$(rate "$@")"
  [ "$all" -lt "${RATE_MIN:-5}" ] || [ $((ok * 100)) -ge $((${PASS_RATE:-70} * all)) ]
}

# show_results: the success rate of each model, for the developer
show_results() {
  local m p h ok all note
  [ -s "$RESULTS" ] || { echo "There are no results yet."; return; }
  while IFS='	' read -r m p h; do
    read -r ok all <<< "$(rate "$m" "$p" "$h")"
    [ "$all" -gt 0 ] || continue
    note=""
    [ -z "${STRONG_MODEL:-}" ] || good_enough "$m" "$p" "$h" || note=", now done by others"
    echo "$m, $h in $p: $ok of $all passed ($((ok * 100 / all))%)$note"
  done <<< "$(cut -f 2-4 "$RESULTS" | sort -u)"
}
