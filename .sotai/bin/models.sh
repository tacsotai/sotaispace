# Model definitions. Sourced through settings.sh. Works with bash 3.2.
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

# phase_models <phase>: the models config.env names for it
phase_models() {
  case "$1" in
    inception) echo "$INCEPTION_MODELS" ;;
    construction) echo "$CONSTRUCTION_MODELS" ;;
    operation) echo "$OPERATION_MODELS" ;;
  esac
}

# lanes: one line for each server, with the models in use there. Models on the same
# server take turns; the others work at the same time.
lanes() {
  local m seen=" "
  for m in $INCEPTION_MODELS $CONSTRUCTION_MODELS $OPERATION_MODELS; do
    case "$seen" in *" $m "*) continue ;; esac
    seen="$seen$m "
    use_model "$m"
    [ "$health" = - ] && health="-$m"
    printf '%s\t%s\n' "$health" "$m"
  done | awk -F '\t' '!($1 in at) { at[$1] = ++n } { l[at[$1]] = l[at[$1]] " " $2 } END { for (i = 1; i <= n; i++) print substr(l[i], 2) }'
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
}
