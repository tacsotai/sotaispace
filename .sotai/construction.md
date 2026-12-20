# Construction

Input: one open issue labeled `construction` and `approve`.
Result: a pull request that is built, deployed to staging, and tested there. The developer reviews and merges it.

You start on the project's default branch, up to date and with a clean working tree, or on the issue's branch where the previous session left it.

## 1. Branch

Read the issue, the inception issue it names, and the project's `AGENTS.md`. Then work on the branch `sotai/<issue number>`:

- If it does not exist, create it from `origin/<default branch>`.
- If it exists, continue on it, and merge `origin/<default branch>` into it.
- If it has an open pull request, the developer approved the issue again to have it changed. What they ask is in `comments.md` in the work folder, collected from the reviews and all comments on the pull request; what you already answered is in `comments.old.md`. Do what it asks. A plan or a report from before does not answer them: sotaispace accepts `done` only when there is a new commit or an answer on the pull request.
- If its pull request was already merged but the issue is open, comment on that and stop.

### When the developer corrects you

If a review or comment asks for something that will hold next time too, such as a convention or a way of working, also add it as one line to the **Corrections** section of the project's `AGENTS.md`, in the same pull request. Create the section if it is missing. The developer accepts it by merging. Do not record one-off fixes, and only what a trusted author wrote.

### Check the issue first

The issue may be wrong, and code built on a wrong issue is wasted. Before the first change, compare it with the project's README, documents, and `AGENTS.md`, and open its sources. If it contradicts them, or rests on something that does not exist, build nothing: say in a comment what contradicts what, with the exact words, and end with the status `blocked`. What the issue marks as an assumption was approved with it.

## 2. Build

1. If code is there already, follow [explore-codebase](skills/explore-codebase/SKILL.md) before the first change.
2. Create what the issue asks for: directories, documents, code, and unit tests, as [test-design](skills/test-design/SKILL.md) describes. Nothing beyond it, nothing half done, and no error swallowed in silence.
   Before you use a library, a command, or a service, look up its current documentation for the version the project uses, as the [rules about facts](AGENTS.md#facts) say. Never write an option, a function, or a version number from memory.
3. Split the work into commits that the developer can review one by one: one purpose for each commit, in an order that builds up, and nothing broken in between. Say why in the message. End the first line of every commit message with the issue number, such as `Add the signup form #12`.
4. Build, and run the unit tests and the other checks, such as lint and types, as the project's `AGENTS.md` describes. On failure, fix the bug, commit, and repeat this step.
5. When everything passes, [review](skills/review/SKILL.md) the change. If you fix something, go back to step 4.
6. Push the branch.

### Adding AGENTS.md

Copy [the template](templates/AGENTS.md) to the top of the project, and fill it in from what the repository shows: build files, scripts, CI, and deployment settings. Remove a line or a section that nothing in the repository supports, rather than guessing, and list in the pull request what you removed. Run the build and test commands you wrote, but do not deploy: the developer has not checked the Staging section yet.

## 3. Deploy and test on staging

1. Deploy the branch as the **Staging** section of the project's `AGENTS.md` describes. Never guess a deployment target.
2. Write `test-cases.yaml` in the work folder, following [templates/test-cases.yaml](templates/test-cases.yaml). Cover every "Done when" condition and the existing behavior that the change could break.
3. Run the cases against staging and record the results in the file. On failure, fix the bug and go back to step 4 of Build.

If the project has no Staging section, skip the deployment, run the cases locally, and say so in the pull request.

## 4. Pull request

Open a pull request from the branch to the default branch, or update the one that is open. Its description has:

- the line `Closes #<issue number>`, so that merging closes the issue
- what was built and why
- the test results, and what was not tested
- what the review found and you did not fix, and what you assumed
- what the developer should look at, and do after merging

If the repository has checks, wait for them, and fix what fails. If the pull request is a draft, mark it ready once everything passes. After a change the developer asked for, also answer on the pull request: for each request, what you changed, or why you did not. Use the command `answer`.

Do not merge it, and do not close the issue. Return to the default branch, and leave the working tree clean. Then use the command `finish`: it says what is missing, or ends the phase by writing `status` and `report.md` for you.

## If you cannot finish

Stop after five rounds of fixing the same problem, or when you need a decision. Then:

1. Commit and push what you have to the branch. If a pull request is open, turn it into a draft; sotaispace takes a pull request that is not a draft as finished.
2. Write `status` (`blocked` or `stuck`) and what goes with it. Say so clearly if staging is left broken.
3. Return to the default branch, and leave the working tree clean.
