# Set hours: whether the clock is inside the hours a machine or a model may be used.
# Sourced by models.sh and lend/lend.sh. Works with bash 3.2.
#
# A day is a workday or a free day, and each kind has its own hours. FREE_DAYS
# names the free days of the week. A date in the holiday file is a free day when
# HOLIDAYS is "free", and a workday when it is "work".
# Hours are ranges such as "09:00-12:00 13:00-18:00". A range that ends before it
# starts, such as "19:00-08:00", covers the early morning and the evening of the
# same day. "-" means no hours.

# check_hours <hours ...>: are these well-formed ranges?
check_hours() {
  local r
  for r in "$@"; do
    [ "$r" = - ] && continue
    [[ "$r" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]-(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$ ]] || return 1
  done
}

# check_days: are FREE_DAYS and HOLIDAYS well formed? Prints what is not.
check_days() {
  local d
  for d in ${FREE_DAYS-Sat Sun}; do
    case "$d" in Mon|Tue|Wed|Thu|Fri|Sat|Sun) ;; *) echo "FREE_DAYS must name days such as Sat Sun: $d"; return 1 ;; esac
  done
  case "${HOLIDAYS:-free}" in free|work) ;; *) echo "HOLIDAYS must be free or work: $HOLIDAYS"; return 1 ;; esac
}

# free_day <holiday file>: is today a free day?
free_day() {
  local listed=1
  [ -f "$1" ] && sed -e 's/#.*//' -e 's/[[:space:]]//g' "$1" | grep -qxF "$(date +%F)" && listed=0
  if [ "$listed" = 0 ]; then [ "${HOLIDAYS:-free}" = free ]; return; fi
  case " ${FREE_DAYS-Sat Sun} " in *" $(LC_ALL=C date +%a) "*) return 0 ;; esac
  return 1
}

# within_hours <workday hours> <free day hours> <holiday file>: is now inside them?
within_hours() {
  local hours="$1" now r from to
  free_day "$3" && hours="$2"
  now="$(date +%H:%M)"; now=$((10#${now:0:2} * 60 + 10#${now:3:2}))
  for r in $hours; do
    [ "$r" = - ] && continue
    from=$((10#${r:0:2} * 60 + 10#${r:3:2})); to=$((10#${r:6:2} * 60 + 10#${r:9:2}))
    if [ "$from" -le "$to" ]; then
      [ "$now" -ge "$from" ] && [ "$now" -lt "$to" ] && return 0
    else
      { [ "$now" -ge "$from" ] || [ "$now" -lt "$to" ]; } && return 0
    fi
  done
  return 1
}
