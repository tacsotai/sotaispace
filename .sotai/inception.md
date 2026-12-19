# Inception

Input: one open issue labeled `inception` and `approve`.
Result: issues labeled `construction` that the developer can approve one by one.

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

Use the MCP servers and web search you have. Check facts against primary sources, link them, and say plainly what you could not confirm. Mark legal and tax findings as drafts for a professional to review. Where it applies, use the [security baseline](skills/security-baseline/SKILL.md) for the security part.

## 3. Construction issues

Split the work into issues and create them in this project's repository, in the order they should be built.

- Look for construction issues that already belong to this inception issue first. Do not create them twice.
- If the default branch has no `AGENTS.md`, or it still holds the `...` of [the template](templates/AGENTS.md), the first issue is "Add AGENTS.md", and every other issue depends on it. Do not create it twice for one project: if an open issue does this already, depend on that one.
- Keep each issue small enough to build, test, and review as one pull request. It may produce code, documents, or both.
- Write each body so that it can be approved without reading anything else:
  - the line `Inception: #<number>` first, on its own, exactly like this; sotaispace uses it to link the issues
  - **What** will be built
  - **Why**, with links to the sources
  - **Done when**: conditions that a test or a command can check, including the unusual cases from the [corner checklist](skills/corner-checklist/SKILL.md)
  - **Assumptions** and **Out of scope**, when there are any
  - the line `Depends on: #<number>, #<number>`, on its own, when it needs other construction issues first. sotaispace waits until those are closed, so list only real dependencies
- If another project has to change too, do not create issues there. Describe what it needs in the closing comment.

## 4. Review

[Review](skills/review/SKILL.md) the issues you created, and correct them. Never change an issue that is labeled `approve` already; name the problem in the closing comment.

## 5. Closing comment

When all issues exist, comment on the inception issue: a short summary of the findings, the list of construction issues, effects on other projects, and any decision the developer has to make. End the comment with this line, which tells sotaispace that the phase is complete:

`<!-- sotai:inception -->`

If you cannot complete the phase, leave that line out.

Leave the inception issue open. sotaispace closes it once all its construction issues are closed.
