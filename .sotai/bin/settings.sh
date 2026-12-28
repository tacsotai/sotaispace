# Load config.env and the functions it calls. Sourced by the other scripts, which
# set SOTAI and WORKSPACE first. Works with bash 3.2.
# shellcheck source=models.sh
source "$SOTAI/bin/models.sh"
# shellcheck source=files.sh
source "$SOTAI/bin/files.sh"
# shellcheck source=services.sh
source "$SOTAI/bin/services.sh"
# shellcheck source=notify.sh
source "$SOTAI/bin/notify.sh"
# shellcheck source=/dev/null
[ ! -f "$SOTAI/config.env" ] || source "$SOTAI/config.env"
