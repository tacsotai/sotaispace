# GitHub

For what `hub.sh` does not offer, use `gh`. It is logged in.

- Whether an author is trusted: `author_association` is `OWNER`, `MEMBER`, or `COLLABORATOR` in `gh api repos/<owner>/<repo>/issues/<number>/comments`. A pull request has three lists: the conversation is there too, under the number of the pull request, the comments on lines are in `pulls/<number>/comments`, and the reviews in `pulls/<number>/reviews`.
- Create a construction issue: `gh issue create --label construction --title "..." --body-file <file>`
- Open a pull request: `gh pr create --base <default branch> --head sotai/<issue number> --title "..." --body-file <file>`
- Comment on a pull request: `gh pr comment <number> --body-file <file>`
- Wait for the checks: `gh pr checks --watch`
- Turn a pull request into a draft: `gh pr ready --undo`. Mark it ready: `gh pr ready`
