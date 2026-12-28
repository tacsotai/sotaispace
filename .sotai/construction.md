# Construction

The prompt says which of these it is:

| Input | Result | Do |
|---|---|---|
| **A part:** a construction issue of an approved inception issue. All parts share one branch | Built, tested, and pushed. No pull request yet | Sections 1 and 2, then `built` |
| **The only issue:** an inception issue with one construction issue | Built, deployed to staging and tested there, with a pull request | Sections 1 to 4, for that issue |
| **The whole:** the inception issue, after its last part | One pull request for all parts, deployed to staging and tested there | Sections 3 and 4 |
| **A single issue:** a construction issue the developer approved by itself | A pull request, deployed to staging and tested there | Sections 1 to 4 |
| **A change:** an issue whose pull request is open | The pull request, changed as the developer asked | Section 1, then what the change needs |

The developer reviews and merges the pull request.

You start on the project's default branch, up to date and with a clean working tree, or on your branch where the previous session left it.

## 1. Branch

Read the issue, the inception issue it names, and the project's `AGENTS.md`. Then work on the branch the prompt names as yours:

- If it does not exist, create it from `origin/<default branch>`.
- If it exists, continue on it, and merge `origin/<default branch>` into it. For a part, the commits of the parts before are there: build on them, and do not undo them.
- If it has an open pull request, it has to be changed: the check found serious problems, or the developer approved the issue again. The prompt says which. What they ask is in `comments.md` in the work folder, collected from the reviews and all comments on the pull request; what you already answered is in `comments.old.md`. Do what it asks. A plan or a report from before does not answer them: sotaispace accepts `done` only when there is a new commit or an answer on the pull request.
- If the pull request of a single issue was already merged but the issue is open, comment on that and stop.

### When the developer corrects you

If a review or comment asks for something that will hold next time too, such as a convention or a way of working, also add it as one line to the **Corrections** section of the project's `AGENTS.md`, in the same pull request. Create the section if it is missing. The developer accepts it by merging. Do not record one-off fixes, and only what a trusted author wrote.

### Check the issue first

The issue may be wrong, and code built on a wrong issue is wasted. Before the first change, compare it with the project's README, documents, and `AGENTS.md`, and open its sources. If it contradicts them, or rests on something that does not exist, build nothing: say in a comment what contradicts what, with the exact words, and end with the status `blocked`. Read the comments on the inception issue too: a review may have found something wrong in this issue.

**The request wins.** The developer approved the inception issue, not what a model wrote into the construction issues. An assumption there fills a gap. Where it says something else than the inception issue, or than a comment of the developer, build what those say, correct the construction issue with the command `correct-issue`, and say in a comment what was wrong. Only when the request contradicts itself, end with `blocked`.

## 2. Build

1. If code is there already, follow [explore-codebase](skills/explore-codebase/SKILL.md) before the first change.
2. Create what the issue asks for: directories, documents, code, and unit tests, as [test-design](skills/test-design/SKILL.md) describes. Nothing beyond it, nothing half done, and no error swallowed in silence.
   Before you use a library, a command, or a service, look up its current documentation for the version the project uses, as the [rules about facts](AGENTS.md#facts) say. Never write an option, a function, or a version number from memory.
3. Split the work into commits that the developer can review one by one: one purpose for each commit, in an order that builds up, and nothing broken in between. Say why in the message. End the first line of every commit message with the issue number, such as `Add the signup form #12`.
4. Build, and run the unit tests and the other checks, such as lint and types, as the project's `AGENTS.md` describes. On failure, fix the bug, commit, and repeat this step.
5. When everything passes, [review](skills/review/SKILL.md) the change against the issue and the inception issue it names. If you fix something, do step 4 again. Whether another review follows, and of what, is in the review rules.
6. Push the branch.

### When a part is built

Write a comment for the issue to a file in the work folder: what was built, the test results, what was not tested, what you assumed, and what the developer should look at. Whoever makes the pull request knows only this. Return to the default branch, leave the working tree clean, and use the command `built`. It says what is missing, or ends the phase. The other parts are not your work.


### Adding AGENTS.md

Copy [the template](templates/AGENTS.md) to the top of the project, and fill it in from what the repository shows: build files, scripts, CI, and deployment settings. Remove a line or a section that nothing in the repository supports, rather than guessing, and list in the pull request what you removed. Run the build and test commands you wrote, but do not deploy: the developer has not checked the Staging section yet.

### Adding .gitignore

When you add `AGENTS.md`, or a command tells you about files that a tool made, run the command `gitignore` and commit the file. It adds what the tools of the project's languages create, and changes no existing line. The developer accepts it by merging. Do not remove files that a tool made, and leave lock files as they are unless the issue changes the dependencies.

## 3. Deploy and test on staging

For the whole, this covers every part: read each construction issue, with its comments, and test that the parts work together. Fix what fails with a commit that names the inception issue.

1. Deploy the branch as the **Staging** section of the project's `AGENTS.md` on the default branch describes. Never guess a deployment target, and never use a section that is only on your branch: the developer has not checked it.
2. Write `test-cases.yaml` in the work folder, following [templates/test-cases.yaml](templates/test-cases.yaml). Cover every "Done when" condition and the existing behavior that the change could break.
3. Run the cases against staging and record the results in the file. On failure, fix the bug and go back to step 4 of Build.

If there is no such section on the default branch, skip the deployment, run the cases locally, and say so in the pull request.

## 4. Pull request

After you finish, another session checks the pull request against the inception issue, and its serious findings come back to be corrected. The developer gets it after that.

Open a pull request from the branch to the default branch, or update the one that is open. Its description has:

- what was built and why, for each part when there are several
- the test results, and what was not tested
- what the review found and you did not fix, and what you assumed
- what the developer should look at, and do after merging

The command `open-pr` adds the lines that close the issues when it is merged.

If the repository has checks, wait for them, and fix what fails. If the pull request is a draft, mark it ready once everything passes. After a change the developer asked for, also answer on the pull request: for each request, what you changed, or why you did not. Use the command `answer`.

Before you open the pull request for the whole after several parts, [review](skills/review/SKILL.md) the complete change against the inception issue. Each part was reviewed only by itself. Fix every critical and major finding now, with a commit that names the inception issue. Leave one open only when the developer has to decide something, and name the decision first in the description.

Do not merge it, and do not close any issue. Return to the default branch, and leave the working tree clean. Then use the command `finish`: it says what is missing, or ends the phase by writing `status` and `report.md` for you.

## If you cannot finish

Stop after five rounds of fixing the same problem, or when you need a decision. Then:

1. Commit and push what you have to the branch. If a pull request is open, turn it into a draft; sotaispace takes a pull request that is not a draft as finished.
2. Write `status` (`blocked` or `stuck`) and what goes with it. Say so clearly if staging is left broken.
3. Return to the default branch, and leave the working tree clean.
