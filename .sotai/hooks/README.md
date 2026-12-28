# Hooks

A rule that is only written down is sometimes forgotten. These hooks enforce the ones a program can check. They work only in the sessions sotaispace starts, not in yours.

| Hook | Agents | What it does |
|---|---|---|
| `git/` | all | Refuses a push to another branch than the one of the session, `sotai/<issue number>`, a force-push, a push from another project, a commit that adds what looks like a secret, new files that a tool made ([generated.txt](../generated.txt)), that may hold secrets, or that are binary and larger than 5 MB, and a commit message without the issue number in its first line. Then runs the project's own hooks |
| `guard.sh` | Claude Code | Refuses merging, adding `approve`, force-pushing, and skipping the git hooks |
| `finish.sh` | Claude Code | Reminds a `whole` model once when it stops without `status` and `report.md` |

- `run.sh` turns on the git hooks for every agent. Claude Code loads the other two through `--settings "$SOTAI/hooks/claude.json"` in `config.env`.
- For OpenCode, [templates/opencode.json](../templates/opencode.json) refuses the same commands with its permissions.
- The commands of each Git service are in `services/<name>.guard`: one extended regular expression per line, matched from the start of a command.

They catch mistakes. They are not a sandbox: an agent that tries can get around them. Protect the default branch on your Git service too.
