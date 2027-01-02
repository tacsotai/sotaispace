# Git services

sotaispace needs a service with issues, labels, comments, and pull requests. To add one, write three files here, and name the server in `config.env` with `git_service <host> <name>`. A function of your own must not have the name of one in `bin/`: `run.sh` loads both.

`<name>.md` tells the agent which commands to use for what `hub.sh` does not offer. See [github.md](github.md).

`<name>.guard` is optional. It lists the commands that only the developer may use, such as merging. See [hooks](../hooks/README.md).

`<name>.sh` is for `run.sh`, `add.sh`, and [hub.sh](../bin/hub.sh), the commands the agent uses. It is loaded for each project, with `host` (with its port, if it has one) and `slug` (`owner/repo`) set, and defines these functions. They print plain lines, and fail when the service cannot be reached. "Trusted" means written by somebody who can push to the repository.

| Function | What it does |
|---|---|
| `service_tools` | Print the commands it needs |
| `service_login` | Fail, and say how to log in, when not logged in |
| `service_clone <folder>` | Clone the project |
| `service_create <folder>` | Create a private repository with the name of the folder, which has a first commit, and add it there as `origin` |
| `service_join <folder>` | Optional. Prepare a clone that the developer made, such as its login |
| `service_open` | Check access; set `slug`, `web` (the project's URL), and `default_branch` |
| `issue_url <number>` | Print the URL of an issue |
| `approved_issues <label>` | Print the numbers of trusted open issues with `approve` and this label |
| `linked_states <number>` | Print `open` or `closed` for each trusted construction issue with the line `Inception: #<number>` |
| `linked_issues <number>` | Print the numbers of the trusted open construction issues with the line `Inception: #<number>` |
| `issue_title <number>` | Print the title of an issue |
| `issue_body <number>` | Print the text of an issue |
| `issue_state <number>` | Print `open` or `closed` |
| `comments_with <number> <text>` | Print the IDs of trusted comments that contain the text |
| `ready_pr <number>` | Print the URL of the open pull request from `sotai/<number>`, unless it is a draft or comes from a fork |
| `approved_at <number>` | Print when `approve` was last added to the issue, also when it was removed since. Read it from the history of the issue, not from a list, which may be out of date |
| `change_request <number>` | Print when `approve` was last added to the issue, if that was after the pull request that `ready_pr` prints was opened. Otherwise print nothing. `newer_approval` in [services.sh](../bin/services.sh) compares the times |
| `pr_comments_with <number> <text>` | Print the IDs of trusted comments that contain the text on a pull request, given by its own number |
| `pr_comments <number>` | Print everything trusted authors wrote on a pull request, given by its own number: reviews, the conversation, and comments on lines. One line for each, in any order, with tabs between the time, the author, the place (`<file>:<line>`, or `-`), and the text in base64 |
| `issue_comments <number>` | The same for an issue. The place is always `-` |
| `open_issues` | Print the trusted open issues, one on each line: `#<number> <title> [<labels>]` |
| `open_pr <number>` | Print the number of the open pull request from `sotai/<number>`, also when it is a draft |
| `pr_text <number>` | Print the number, state, branch, title, and description of a pull request, to read |
| `pr_state <number>` | Print `open`, `merged`, or `closed` for a pull request, given by its own number |
| `comment_file <number> <file>` | Comment on an issue with the text in the file |
| `comment_pr <number> <file>` | The same on a pull request |
| `create_issue <title> <file> [label]` | Create an issue, with the label if there is one, and print its URL |
| `update_issue <number> <file>` | Replace the text of an issue |
| `create_pr <branch> <title> <file>` | Open a pull request to the default branch, and print its URL |
| `update_pr <number> <title> <file>` | Change the title and the description of a pull request |
| `draft_pr <number>`, `ready_pr_again <number>` | Turn a pull request into a draft, or mark it ready |
| `pr_checks <number>` | Wait for the checks of a pull request, and print their results. Fail when one failed |
| `comment_issue <number> <text>` | Comment on an issue |
| `close_issue <number> <text>` | Comment on an issue and close it |
| `remove_approve <number>` | Remove the label `approve` |
| `list_labels` | Print the names of the labels |
| `create_label <name> <color> <description>` | Create a label. The color is six hex digits |
