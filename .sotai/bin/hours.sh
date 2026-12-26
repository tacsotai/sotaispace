# A range of hours such as "06:00-08:00". Sourced by models.sh. Works with bash 3.2.
# One that ends before it starts, such as "22:00-02:00", goes on past midnight.

# check_hours <range>: is it well formed?
check_hours() {
  [[ "$1" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]-(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$ ]]
}

# within_hours <range>: is it that time now?
within_hours() {
  local r="$1" now from to
  now="$(date +%H:%M)"; now=$((10#${now:0:2} * 60 + 10#${now:3:2}))
  from=$((10#${r:0:2} * 60 + 10#${r:3:2})); to=$((10#${r:6:2} * 60 + 10#${r:9:2}))
  if [ "$from" -le "$to" ]; then [ "$now" -ge "$from" ] && [ "$now" -lt "$to" ]
  else [ "$now" -ge "$from" ] || [ "$now" -lt "$to" ]; fi
}
