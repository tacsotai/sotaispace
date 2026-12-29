# Inception

Input: one open issue labeled `inception` and `approve`.
Result: issues labeled `construction`. sotaispace builds them right after this phase, one after the other on one branch, and hands the developer one pull request for all of them. Nobody checks them in between, so what is wrong in an issue ends up in the code.

Do not change any file in the project in this phase.

## 1. Repository interconnection

1. Read the issue and its comments, then the project: README, `AGENTS.md`, documents, code, and other issues.
2. The prompt lists the other projects in the workspace. For each one that could be related, read its issues and its repository. Read the code through its remote branch (`git show origin/HEAD:<path>`), because the working tree may be out of date.
3. Where the request touches existing code, follow [explore-codebase](skills/explore-codebase/SKILL.md) as far as reading goes.
4. Work out how they affect each other: shared APIs, data, names, accounts, releases, and work already planned elsewhere.

## 2. Investigation

Look at the request from each side in the table under [Basic choices](#basic-choices), and any other side this project needs. Keep only what matters for this request.

Use the MCP servers and web search you have. Check facts against primary sources, as the [rules about facts](AGENTS.md#facts) say, and say plainly what you could not confirm. Keep each source with its exact words in `sources.md` in the work folder; the issues need them. You cannot decide whether a right is infringed or a law is met: search, write what you found and where, and mark legal and tax findings as drafts for a professional to review. Use the [security baseline](skills/security-baseline/SKILL.md) for the security part.

### Basic choices

The developer makes the basic choices, because changing them later means building again. Settle them before you create an issue.

1. Write `choices.md` in the work folder, with one line for each side:

   | Side | What to settle |
   |---|---|
   | Users | Who it is for, how many users and requests, how fast that grows |
   | Business | Whether customers exist and pay, market size (TAM, SAM, SOM) with the calculation and its sources, pricing, costs, and when it makes a profit; payments and tax |
   | Marketing | Competitors and alternatives, what makes this one different, how people find it |
   | Legal | Rights of others: trademarks (also for the name), patents, copyright, designs. Licenses of what is used. Privacy, consumer protection, terms of use, the rules of the trade and of each country it is offered in |
   | Security | What has to be protected and from whom, who may do what, how users sign in, what can be reached from the internet |
   | Technology | Language, frameworks for the server and the screens, CSS, database, dependencies, limits of the platform |
   | Architecture | How the parts work together, threads, how it scales |
   | Infrastructure | Which cloud or own machines, regions, how much CPU and memory, running costs |
   | Operation | Deployment, logs with times, monitoring, backup, errors and timeouts, support, how long data is kept |

   Begin a line with `[x]` when the side is settled or does not matter for this request, and say why. Begin it with `[ ]` when a choice is open. For example:

   ```
   - [x] Users: about 50 employees, says the request
   - [x] Marketing: does not matter, only our own staff uses it
   - [ ] Technology: Java, says README.md. The framework is open
   ```

   Security always matters: never write that it does not. Follow the [security baseline](skills/security-baseline/SKILL.md).

   A choice is settled when the request, a comment of the developer, or the project says it, or when the code uses it already.
2. If the request says that you may choose, choose yourself, and change `[ ]` to `[x]`.
3. If a `[ ]` is left, ask the developer. Write one table with all open choices: two or three candidates for each, your recommendation, and the reason. Write below it how to answer: label the issue `approve` again to accept the recommendations, and comment before that to change one. Post it with the command `ask`, and stop.
4. When the developer has approved again, read the comments below your question. Without a comment on a choice, take your recommendation. Change `[ ]` to `[x]`.
5. Write into each construction issue the choices it needs, and its protections as conditions under **Done when**. Let the first issue add all choices to the **Decisions** section of the project's `AGENTS.md`, one line for each, with the reason.

## 3. Construction issues

The prompt says how much one session can build. When the request fits in that, write one issue for all of it: one session that sees everything makes fewer mistakes where parts meet. Otherwise split the work, and create the issues in the order they should be built. When in doubt, split.

- Look for construction issues that already belong to this inception issue first. Do not create them twice.
- If the default branch has no `AGENTS.md`, or it still holds the `...` of [the template](templates/AGENTS.md), it has to be added first. With one issue for the whole request, that is a part of the issue. With several, the first issue is "Add AGENTS.md", and the others depend on it. If an open issue does this already, depend on that one.
- Keep each issue small enough for one session, tests included. It may produce code, documents, or both.
- Keep all of them together small enough for the developer to review as one pull request. If the request is larger, create only the issues for a first part that is useful by itself, and propose the rest in the closing comment, as inception issues to open.
- If the request cannot be split without a decision that only the developer can make, do not guess: ask in a comment, and end with the status `blocked`.
- If another project has to change too, do not create issues there. Describe what it needs in the closing comment.
- Write each body so that it can be built without reading anything else:
  - the line `Inception: #<number>` first, on its own, exactly like this; sotaispace uses it to link the issues
  - **What** will be built
  - **Why**
  - **Done when**: conditions that a test or a command can check, including the unusual cases from the [corner checklist](skills/corner-checklist/SKILL.md)
  - **Assumptions** and **Out of scope**, when there are any. A technology, service, or limit that the project does not name is your proposal: say so here, with the reason
  - the line `Sources:`, and below it one line for each source of a claim, with its exact words
  - the line `Depends on: #<number>, #<number>`, on its own, when it needs other construction issues first. sotaispace builds those first. One from another inception issue has to be closed first, so list only real dependencies

These three lines are read by a program. Write them in English and exactly like this, without bold and without a comment behind them:

```
Inception: #2

Sources:
- README.md: "exact words from the file on the default branch"
- https://example.com/docs/page: "exact words from the page"
- #2: "exact words from an issue"

Depends on: #3, #4
```

A file in another project of the workspace is `<project folder>:<path>`.

Create the issues one at a time, those that others depend on first, so that you know the numbers:

1. Write the body to a file in the work folder.
2. Run `"$SOTAI/bin/check.sh" draft <file>` in the project folder. Fix every `error`; the issue cannot be created before. Compare every `note` with what you meant: it shows the titles of the issues you named. Every `warning` is a name the project does not mention, or a page that could not be read: correct it, or explain it under **Assumptions**.
3. Create the issue from that file with the command `create-issue`.

Never change a quote or a claim only to get past the check. If the source does not say it, the claim is wrong or an assumption.

## 4. Review

[Review](skills/review/SKILL.md) the issues you created, and correct them. Then run `"$SOTAI/bin/check.sh" inception <number of the inception issue>` and fix every `error`. sotaispace runs the same check when you finish, and the phase does not end before it passes. Never change an issue that is labeled `approve` or built already; name the problem in the closing comment.

## 5. Closing comment

When all issues exist, comment on the inception issue: a short summary of the findings, the list of construction issues, the basic choices from `choices.md`, effects on other projects, and the assumptions the developer should know about. The work goes on without an answer. Post it with the command `end-inception`, which tells sotaispace that the phase is complete. If you cannot complete the phase, use `comment` instead.

Leave the inception issue open. Merging the pull request closes it.
