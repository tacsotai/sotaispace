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

Look at the request from each of these sides, and keep only what matters for this issue:

- **Tech:** architecture, platform limits, regions, dependencies, security, running costs
- **Marketing:** who it is for, whether they need it, alternatives, how they will find it
- **Legal:** licenses, trademarks, privacy, terms, regulations
- **Finance:** pricing, payments, tax, budget
- **Operations:** deployment, monitoring, support, incidents, data retention
- Any other side this project needs

Use the MCP servers and web search you have. Check facts against primary sources, as the [rules about facts](AGENTS.md#facts) say, and say plainly what you could not confirm. Keep each source with its exact words in `sources.md` in the work folder; the issues need them. Mark legal and tax findings as drafts for a professional to review. Where it applies, use the [security baseline](skills/security-baseline/SKILL.md) for the security part.

## 3. Construction issues

The prompt says how much one session can build. When the request fits in that, write one issue for all of it: one session that sees everything makes fewer mistakes where parts meet. Otherwise split the work, and create the issues in the order they should be built. When in doubt, split.

- Look for construction issues that already belong to this inception issue first. Do not create them twice.
- If the default branch has no `AGENTS.md`, or it still holds the `...` of [the template](templates/AGENTS.md), the first issue is "Add AGENTS.md", and every other issue depends on it. With one issue for the whole request, adding it is a part of that issue instead. Do not create it twice for one project: if an open issue does this already, depend on that one.
- Keep each issue small enough for one session, tests included. It may produce code, documents, or both.
- Keep all of them together small enough for the developer to review as one pull request. If the request is larger, create only the issues for a first part that is useful by itself, and propose the rest in the closing comment, as inception issues to open.
- If the request cannot be split without a decision that only the developer can make, do not guess: ask in a comment, and end with the status `blocked`.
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
- If another project has to change too, do not create issues there. Describe what it needs in the closing comment.

## 4. Review

[Review](skills/review/SKILL.md) the issues you created, and correct them. Then run `"$SOTAI/bin/check.sh" inception <number of the inception issue>` and fix every `error`. sotaispace runs the same check when you finish, and the phase does not end before it passes. Never change an issue that is labeled `approve` or built already; name the problem in the closing comment.

## 5. Closing comment

When all issues exist, comment on the inception issue: a short summary of the findings, the list of construction issues, effects on other projects, and the assumptions the developer should know about. The work goes on without an answer. Post it with the command `end-inception`, which tells sotaispace that the phase is complete. If you cannot complete the phase, use `comment` instead.

Leave the inception issue open. Merging the pull request closes it.
