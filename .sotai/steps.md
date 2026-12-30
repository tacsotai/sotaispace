# One step at a time

You handle one small step in this session. sotaispace starts a new session for the next one, possibly with a different model, so everything the next session needs must be in the work folder or in commits.

Look at `plan.md` in the work folder:

1. **It does not exist.** Read the issue and the phase rules, split the whole phase into small steps that a command or a file can confirm, and write them to `plan.md` as a checklist (`- [ ] ...`). Make the review a step of its own: no session reviews its own work. Add a step that fixes the findings in `review.md`, and one for a second review only when a critical or major one was fixed. In inception, look at each side of the [basic choices](skills/basic-choices/SKILL.md) in a step of its own, and make asking the developer a step after them. Include the last steps too: in construction these are staging and the pull request, or the command `built` for a part, in inception the closing comment, in operation the issues and the report. Then stop.
2. **It has unchecked steps.** Do the first one. The prompt says when to do more than that, or only a part of it. Confirm the result, commit if you changed the project, mark the step `- [x]`, and add what you learned in one line below it. Then stop.
3. **Every step is checked.** Confirm that the result the phase asks for exists, including anything the developer asked for since. If something is missing, add steps for it and stop. Otherwise end the phase: in construction with the command `finish`, or `built` for a part, elsewhere by writing `report.md` and `status`.

- Announcing what you will do is not doing it. Use the tools before you stop.
- When you know a result, write it into its file and mark the step in the next call, before you check, count, or tidy anything else. What only stands in the conversation is lost when the session ends.
- A plan someone else started is yours now. Check it against the facts, and continue it.
- In inception, make each issue a step of its own, with its draft, the check, and the creation. A later session does not see what you read, so keep the exact words of your sources in the work folder.
- When a step is too large, replace it with smaller ones.
- Between steps, stay on the branch you work on. Return to the default branch only in the last step.
- Write `status` only when the phase is done, or when you are blocked or stuck.
