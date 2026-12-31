# Model definitions. Sourced through settings.sh. Works with bash 3.2.
# shellcheck source=hours.sh
source "$SOTAI/bin/hours.sh"
MODELS=""

# model <name> <whole|step> <health URL or -> <command ...>
# Called from config.env, once for each model.
model() {
  if [ $# -lt 4 ] || [[ ! "$1" =~ ^[A-Za-z0-9_]+$ ]] || [[ ! "$2" =~ ^(whole|step)$ ]]; then
    echo "config.env: wrong model line: model $*" >&2; exit 1
  fi
  local name="$1"
  MODELS="$MODELS $name"
  printf -v "MODEL_MODE_$name" '%s' "$2"
  printf -v "MODEL_HEALTH_$name" '%s' "$3"
  shift 3
  printf -v "MODEL_CMD_$name" '%q ' "$@"
}

# use_model <name>: set mode, health, and cmd
use_model() {
  local v
  v="MODEL_MODE_$1"; mode="${!v}"
  v="MODEL_HEALTH_$1"; health="${!v}"
  v="MODEL_CMD_$1"; eval "cmd=(${!v})"
}

# alive: does the model chosen with use_model respond?
alive() { [ "$health" = - ] || curl -sf --max-time 5 -o /dev/null "$health"; }

# address: the server of the model chosen with use_model
address() { printf '%s\n' "$health" | sed -E 's,^([a-z]+://[^/]+).*,\1,'; }

# phase_models <phase>: the models config.env names for it
phase_models() {
  case "$1" in
    inception) echo "$INCEPTION_MODELS" ;;
    construction) echo "$CONSTRUCTION_MODELS" ;;
    operation) echo "$OPERATION_MODELS" ;;
  esac
}

# workers <phase>: the models that share its work. The strong model is not one of
# them, unless it is the only one: it gets what they cannot do.
workers() {
  local m out=""
  for m in $(phase_models "$1"); do [ "$m" = "${STRONG_MODEL:-}" ] || out="$out $m"; done
  echo "${out:-${STRONG_MODEL:-}}"
}

# lanes: one line for each server, with the models in use there. Models on the same
# server take turns; the others work at the same time.
lanes() {
  local m seen=" "
  for m in $INCEPTION_MODELS $CONSTRUCTION_MODELS $OPERATION_MODELS ${STRONG_MODEL:-}; do
    case "$seen" in *" $m "*) continue ;; esac
    seen="$seen$m "
    use_model "$m"
    [ "$health" = - ] && health="-$m"
    printf '%s\t%s\n' "$health" "$m"
  done | awk -F '\t' '!($1 in at) { at[$1] = ++n } { l[at[$1]] = l[at[$1]] " " $2 } END { for (i = 1; i <= n; i++) print substr(l[i], 2) }'
}

# check_helpers: a helper is asked over the address of its server, and nothing else may
# use that server, or both lose their place there
check_helpers() {
  local h m at n mode health cmd
  for h in ${HELPERS:-}; do
    case " $MODELS " in *" $h "*) ;; *) echo "config.env: HELPERS names an unknown model: $h" >&2; return 1 ;; esac
    use_model "$h"; at="$(address)"; n=0
    [ "$health" != - ] || { echo "config.env: a helper needs a health URL: $h" >&2; return 1; }
    for m in $INCEPTION_MODELS $CONSTRUCTION_MODELS $OPERATION_MODELS ${STRONG_MODEL:-} $HELPERS; do
      use_model "$m"; [ "$(address)" != "$at" ] || n=$((n + 1))
    done
    [ "$n" = 1 ] || { echo "config.env: a helper needs a server of its own, and may be named only in HELPERS: $h" >&2; return 1; }
  done
}

# check_models: every phase needs at least one model, and only defined ones
check_models() {
  local phase v m
  for phase in INCEPTION CONSTRUCTION OPERATION; do
    v="${phase}_MODELS"
    [ -n "${!v:-}" ] || { echo "config.env: $v is empty" >&2; return 1; }
    for m in ${!v}; do
      case " $MODELS " in *" $m "*) ;; *) echo "config.env: $v names an unknown model: $m" >&2; return 1 ;; esac
    done
  done
  check_helpers || return 1
  [[ "${ONE_ISSUE_LINES:-1000}" =~ ^[0-9]+$ ]] || { echo "config.env: ONE_ISSUE_LINES must be a number: $ONE_ISSUE_LINES" >&2; return 1; }
  case "${WORK_SIZE:-auto}" in auto|small|normal|large) ;; *) echo "config.env: WORK_SIZE must be auto, small, normal, or large: $WORK_SIZE" >&2; return 1 ;; esac
  [[ "${CHECK_ROUNDS:-3}" =~ ^[0-9]$ ]] || { echo "config.env: CHECK_ROUNDS must be a number from 0 to 9: $CHECK_ROUNDS" >&2; return 1; }
  [ -n "${STRONG_MODEL:-}" ] || return 0
  case " $MODELS " in *" $STRONG_MODEL "*) ;; *) echo "config.env: STRONG_MODEL names an unknown model: $STRONG_MODEL" >&2; return 1 ;; esac
  v="MODEL_MODE_$STRONG_MODEL"
  [ "${!v}" = whole ] || { echo "config.env: STRONG_MODEL must be a whole model: $STRONG_MODEL" >&2; return 1; }
  [ -z "${REVIEW_HOURS:-}" ] || check_hours "$REVIEW_HOURS" || { echo "config.env: REVIEW_HOURS must be empty, or a range such as 06:00-08:00: $REVIEW_HOURS" >&2; return 1; }
  for v in "HAND_OVER_AFTER=${HAND_OVER_AFTER:-2}" "PASS_RATE=${PASS_RATE:-70}" "RATE_MIN=${RATE_MIN:-5}" "RATE_RESULTS=${RATE_RESULTS:-10}" "RATE_DAYS=${RATE_DAYS:-14}"; do
    [[ "${v#*=}" =~ ^[1-9][0-9]*$ ]] || { echo "config.env: ${v%%=*} must be a whole number above 0: ${v#*=}" >&2; return 1; }
  done
}
