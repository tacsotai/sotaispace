#!/usr/bin/env bash
# Claude Code hook, before each shell command: refuses the commands the rules forbid.
# Exit code 2 refuses the command and shows the agent the message. It looks only at
# the start of commands, so text that mentions one is usually let through.
set -uo pipefail
input="$(cat)"

# The input is JSON: a new line is \n, and a quote is \".
start='("command": *"|[;&|(`]|\\n|[[:space:]](do|then|else))[[:space:]]*([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]* +)*'

refuse() { echo "sotaispace refused this command: $* Do not look for a way around it. If the rule stops the work, end with the status blocked and say why." >&2; exit 2; }
has() { printf '%s' "$input" | grep -qE -- "$start$1"; }

has 'git [^;&|]*push[^;&|]* (--force|-f[ "\\])' && refuse "never force-push."
has 'git [^;&|]*(push|commit)[^;&|]* --no-verify' && refuse "do not skip the git hooks."
has '(export +)?(git [^;&|]*core\.hooksPath|GIT_CONFIG_COUNT=|unset +GIT_CONFIG)' && refuse "do not change the git hooks of this session."

# What only the developer does, in the words of the project's Git service
guard="$SOTAI/services/${SOTAI_SERVICE:-none}.guard"
if [ -f "$guard" ]; then
  while IFS= read -r pattern || [ -n "$pattern" ]; do
    case "$pattern" in ''|'#'*) continue ;; esac
    has "$pattern" && refuse "only the developer merges a pull request or adds the label approve."
  done < "$guard"
fi
exit 0
