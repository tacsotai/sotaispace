#!/usr/bin/env bash
# Claude Code hook, when the agent wants to stop: nobody is there to tell it to go on,
# so remind it once when it stops without the files that end a phase.
input="$(cat)"
# A step model ends most of its sessions without them.
[ "${SOTAI_MODE:-}" = whole ] || exit 0
printf '%s' "$input" | grep -qE '"stop_hook_active": *true' && exit 0
if [ -s "$SOTAI_WORK/status" ] && [ -s "$SOTAI_WORK/report.md" ]; then exit 0; fi
echo "The phase has not ended: $SOTAI_WORK/status or $SOTAI_WORK/report.md is missing. Nobody will answer you. Carry on with the phase rules, or write both files with the status blocked or stuck." >&2
exit 2
