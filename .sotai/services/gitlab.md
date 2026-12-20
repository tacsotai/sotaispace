# GitLab

For what `hub.sh` does not offer, use `glab`. It is logged in. What the rules call a pull request is a merge request here, written `!<number>`.

- Whether an author is trusted: their `author.id` is in `glab api --paginate "projects/:fullpath/members/all?per_page=100"` with an `access_level` of 30 or more. Read comments with `glab api --paginate "projects/:fullpath/issues/<number>/notes?per_page=100"`, and for a merge request with `merge_requests/<number>/notes`.
- Create a construction issue: `glab issue create --label construction --title "..." --description "$(cat <file>)" --yes`
- Comment on an issue: `glab issue note <number> --message "$(cat <file>)"`
- Open a merge request: `glab mr create --source-branch sotai/<issue number> --target-branch <default branch> --title "..." --description "$(cat <file>)" --yes`
- Comment on a merge request: `glab mr note <number> --message "$(cat <file>)"`
- Wait for the pipeline: `glab ci status --wait`, or look at `glab ci status` until it ends
- Turn a merge request into a draft: `glab mr update <number> --draft`. Mark it ready: `glab mr update <number> --ready`
