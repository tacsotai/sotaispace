# Final check

Input: a pull request that another session made. The prompt says which.
Result: a verdict, and at most five serious findings. sotaispace posts them on the pull request. After `fail`, the model that made it corrects it without asking anybody, and the check runs again. The developer gets the pull request after that.

You are in a checkout of your own, at the state to check. Change nothing in it that should last, and post, push, and commit nothing. You may build and run it there. Do not deploy: staging is shared, and another session may be using it.

`review.md` in the work folder lists what to check, and keeps your notes. Fill it in line by line, as the prompt says: when time runs out, the next session goes on from there.

1. Read the request: the inception issue with all its comments. That is what the developer approved. Then read the construction issues, the project's `AGENTS.md`, and the pull request with its comments. Where a construction issue says something else than the request, the request is right.
2. **Use the result as the request describes**, before you read the code. Try what a normal user would do, then the likely mistakes: empty or missing input, a wrong value, the same thing twice, data that exists already. What the other session says about its work is a claim, not proof.
3. Read the whole diff, `git diff origin/<default branch>...HEAD`, for what trying does not show, as the part "A change" in [review](skills/review/SKILL.md) describes. Start no subagent.
4. Run the build and the tests as `AGENTS.md` describes, when they run on this machine.

**After a correction**, the prompt says so. Then only look whether each earlier finding is solved, and whether the correction broke something. Do not start from the beginning.

## What counts

Report only what is **serious**: a wrong result, lost data, a security hole, something that was asked for and is missing, or a problem that a normal user would meet. Leave out everything smaller: each round of corrections takes hours on a slow machine. With more than five, take the five that hurt most.

Try each finding before you report it. When you cannot make it happen, it is not a finding.

## What to write

These files in the work folder replace what [AGENTS.md](AGENTS.md) says about them:

- `report.md`: the comment for the developer and for the model that corrects it. The first line is one plain sentence with the result, also sent as a notification. Then each finding: what to do to see it, with the exact command or input, what happens, what the request asks for, with its words, and where in the code. Last, what you could not check.
- `status`, one word: `fail` when there is a serious finding, otherwise `pass`. If you could not check it, write `blocked`, and say why in `report.md`.
- `failed`, only after `fail`, and only for a pull request with several construction issues: the numbers of the issues with a serious finding, one on each line. Leave the file out when the problem lies in how they fit together.

Judge the work, not the model.
