# GitHub

Use `gh`. It is logged in.

- Whether an author is trusted: `author_association` is `OWNER`, `MEMBER`, or `COLLABORATOR` in `gh api repos/<owner>/<repo>/issues/<number>/comments`. For a pull request, also read `pulls/<number>/comments` and `pulls/<number>/reviews`.
- Create a construction issue: `gh issue create --label construction --title "..." --body-file <file>`
- Open a pull request: `gh pr create --base <default branch> --head sotai/<issue number> --title "..." --body-file <file>`
- Comment on a pull request: `gh pr comment <number> --body-file <file>`
- Wait for the checks: `gh pr checks --watch`
- Turn a pull request into a draft: `gh pr ready --undo`. Mark it ready: `gh pr ready`
