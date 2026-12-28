#!/usr/bin/env bash
# Start run.sh when it is due. launchd or systemd calls this every minute,
# because launchd cannot schedule in another time zone.
#   schedule.sh          start the run if a start time has passed since the last check
#   schedule.sh --show   check the settings and print the next start
set -uo pipefail
SOTAI="$(cd "$(dirname "$0")/.." && pwd)"
WORKSPACE="$(dirname "$SOTAI")"
[ -f "$SOTAI/config.env" ] || { echo "Run .sotai/bin/install.sh first." >&2; exit 1; }
# shellcheck source=settings.sh
source "$SOTAI/bin/settings.sh"

fail() { echo "$(date '+[%F %T]') $1" >&2; exit 1; }
RUN_AT="${RUN_AT:-03:00}"; every="${RUN_EVERY:-10m}"; zone="${TIMEZONE:-}"
[[ "$RUN_AT" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || fail "RUN_AT must be HH:MM: $RUN_AT"
minutes=0
if [[ "$every" =~ ^([1-9][0-9]{0,3})([mh])$ ]]; then
  minutes="${BASH_REMATCH[1]}"
  [ "${BASH_REMATCH[2]}" = h ] && minutes=$((minutes * 60))
fi
# Only an interval that divides a day keeps the same start times every day.
{ [ "$minutes" -gt 0 ] && [ $((1440 % minutes)) = 0 ]; } \
  || fail "RUN_EVERY must be minutes or hours that divide a day evenly, such as 1m, 30m, 1h, or 24h: $every"
if [ -n "$zone" ]; then
  # An unknown name would silently mean UTC.
  [[ "$zone" =~ ^[A-Za-z0-9_+/-]+$ ]] && [ -f "/usr/share/zoneinfo/$zone" ] \
    || fail "TIMEZONE must be a name such as Asia/Tokyo: $zone"
  export TZ="$zone"
fi

# slots <mode> <last>: count start times on the wall clock, so that a start time
# stays the same when daylight saving time begins or ends.
#   due <last>   prints run, wait, or hold (the clock was set back: keep <last>)
#   next         prints the next start
slots() {
  perl -MTime::Local=timegm -MPOSIX=floor,strftime -e '
    my ($at, $every, $mode, $last) = @ARGV;
    my ($h, $m) = split /:/, $at;
    sub slot { my @t = localtime shift; floor((timegm(@t[0..5]) - ($h * 60 + $m) * 60) / ($every * 60)) }
    my $now = time;
    if ($mode eq "due") {
      $last = $now if $last !~ /^\d+$/ || $last > $now;
      my $c = slot($now) <=> slot($last);
      print $c > 0 ? "run" : $c < 0 ? "hold" : "wait";
    } else {
      my $t = $now - $now % 60;
      my $s = slot($now);
      $t += 60 while slot($t) <= $s;
      print strftime("%Y-%m-%d %H:%M %Z", localtime $t);
    }' "$RUN_AT" "$minutes" "$@"
}

if [ "${1:-}" = "--show" ]; then
  if [ "$minutes" = 1440 ]; then how="every day at $RUN_AT"; else how="every $every, counted from $RUN_AT"; fi
  echo "sotaispace runs $how, ${zone:-system} time. Next start: $(slots next)"
  if [ -n "${STRONG_MODEL:-}" ] && [ -n "${REVIEW_HOURS:-}" ] && [ "$minutes" -gt 60 ]; then
    echo "Note: $STRONG_MODEL checks only during $REVIEW_HOURS. With RUN_EVERY=\"$every\", no run may start then. Use 1h or less." >&2
  fi
  exit 0
fi

# While another run is going on, do not use up the start time: it starts afterwards.
kill -0 "$(cat "$SOTAI/.lock/pid" 2>/dev/null)" 2>/dev/null && exit 0

due="$(slots due "$(cat "$SOTAI/.last-check" 2>/dev/null)")" || exit 1
[ "$due" = hold ] || date +%s > "$SOTAI/.last-check"
[ "$due" = run ] || exit 0
# Frequent runs fill the log. Keep one older part.
if [ -f "$SOTAI/run.log" ] && [ "$(($(wc -c < "$SOTAI/run.log")))" -gt 5000000 ]; then
  cp "$SOTAI/run.log" "$SOTAI/run.log.1" && : > "$SOTAI/run.log"
fi
exec bash "$SOTAI/bin/run.sh" --scheduled
